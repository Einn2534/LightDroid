using Microsoft.Extensions.Options;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace LightDroid;

public sealed class LightDroidException(string message, int statusCode = StatusCodes.Status400BadRequest)
    : Exception(message)
{
    public int StatusCode { get; } = statusCode;
}

public sealed class StateStore
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web)
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter() }
    };

    private readonly SemaphoreSlim _gate = new(1, 1);
    private readonly string _statePath;
    private readonly string _backupPath;
    private readonly string _mutexName;
    private volatile LightDroidState? _cachedState;
    private long _cachedLastWriteTicks;

    public StateStore(IOptions<LightDroidOptions> options)
    {
        _statePath = Path.Combine(options.Value.DataRoot, "state.json");
        _backupPath = _statePath + ".bak";
        var hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(Path.GetFullPath(_statePath).ToLowerInvariant())));
        _mutexName = $@"Local\LightDroid-StateStore-{hash[..16]}";
    }

    public async Task<LightDroidState> ReadAsync(CancellationToken cancellationToken = default)
    {
        var cached = _cachedState;
        if (cached is not null)
        {
            var ticks = File.Exists(_statePath) ? File.GetLastWriteTimeUtc(_statePath).Ticks : 0L;
            if (ticks == Volatile.Read(ref _cachedLastWriteTicks))
            {
                return cached;
            }
        }

        await _gate.WaitAsync(cancellationToken);
        try
        {
            return await WithCrossProcessLockAsync(() => ReadUnsafeAsync(cancellationToken), cancellationToken);
        }
        finally
        {
            _gate.Release();
        }
    }

    public async Task<LightDroidState> UpdateAsync(
        Func<LightDroidState, LightDroidState> update,
        CancellationToken cancellationToken = default)
    {
        await _gate.WaitAsync(cancellationToken);
        try
        {
            return await WithCrossProcessLockAsync(async () =>
            {
                var current = await ReadUnsafeAsync(cancellationToken);
                var next = NormalizeState(update(current));
                await WriteUnsafeAsync(next, cancellationToken);
                return next;
            }, cancellationToken);
        }
        finally
        {
            _gate.Release();
        }
    }

    private async Task<T> WithCrossProcessLockAsync<T>(Func<Task<T>> action, CancellationToken cancellationToken)
    {
        using var mutex = new Mutex(false, _mutexName);
        var acquired = false;
        try
        {
            var deadline = DateTimeOffset.UtcNow.AddSeconds(15);
            while (!acquired)
            {
                cancellationToken.ThrowIfCancellationRequested();
                try
                {
                    acquired = mutex.WaitOne(100);
                }
                catch (AbandonedMutexException)
                {
                    acquired = true;
                }

                if (!acquired && DateTimeOffset.UtcNow >= deadline)
                {
                    throw new IOException($"Timed out waiting for cross-process state lock '{_mutexName}'.");
                }
            }

            return await action();
        }
        finally
        {
            if (acquired)
            {
                try { mutex.ReleaseMutex(); } catch { }
            }
        }
    }

    private async Task<LightDroidState> ReadUnsafeAsync(CancellationToken cancellationToken)
    {
        if (!File.Exists(_statePath))
        {
            var empty = new LightDroidState();
            _cachedState = empty;
            Volatile.Write(ref _cachedLastWriteTicks, 0L);
            return empty;
        }

        try
        {
            var state = await DeserializeFileWithRetryAsync(_statePath, cancellationToken);
            _cachedState = state;
            Volatile.Write(ref _cachedLastWriteTicks, File.GetLastWriteTimeUtc(_statePath).Ticks);
            return state;
        }
        catch (JsonException ex)
        {
            Console.Error.WriteLine($"[StateStore] Corrupt state file '{_statePath}': {ex.Message}");
            TryQuarantineCorruptFile(_statePath);
            if (File.Exists(_backupPath))
            {
                try
                {
                    var recovered = await DeserializeFileWithRetryAsync(_backupPath, cancellationToken);
                    await WriteUnsafeAsync(recovered, cancellationToken);
                    Console.Error.WriteLine($"[StateStore] Recovered state from backup '{_backupPath}'.");
                    return recovered;
                }
                catch (Exception backupEx)
                {
                    Console.Error.WriteLine($"[StateStore] Backup recovery failed: {backupEx.Message}");
                }
            }

            var fallback = new LightDroidState();
            _cachedState = fallback;
            Volatile.Write(ref _cachedLastWriteTicks, 0L);
            return fallback;
        }
    }

    private static async Task<LightDroidState> DeserializeFileWithRetryAsync(string path, CancellationToken cancellationToken)
    {
        for (var attempt = 0; ; attempt++)
        {
            try
            {
                await using var stream = new FileStream(
                    path,
                    FileMode.Open,
                    FileAccess.Read,
                    FileShare.ReadWrite | FileShare.Delete,
                    64 * 1024,
                    useAsync: true);
                if (stream.Length == 0)
                {
                    throw new JsonException("State file is empty (0 bytes).");
                }

                var raw = await JsonSerializer.DeserializeAsync<LightDroidState>(stream, JsonOptions, cancellationToken)
                    ?? new LightDroidState();
                return NormalizeState(raw);
            }
            catch (Exception ex) when (IsSharingViolation(ex) && attempt < 5)
            {
                await Task.Delay(50 * (attempt + 1), cancellationToken);
            }
        }
    }

    private static LightDroidState NormalizeState(LightDroidState state)
    {
        if (state.SchemaVersion > LightDroidState.CurrentSchemaVersion)
        {
            throw new LightDroidException(
                $"Unsupported state schema version {state.SchemaVersion}.",
                StatusCodes.Status500InternalServerError);
        }

        var devices = state.Devices ?? [];
        var runtimes = new Dictionary<string, DeviceRuntime>(StringComparer.OrdinalIgnoreCase);
        if (state.Runtimes is not null)
        {
            foreach (var pair in state.Runtimes)
            {
                if (!string.IsNullOrWhiteSpace(pair.Key) && pair.Value is not null)
                {
                    runtimes[pair.Key] = pair.Value;
                }
            }
        }

        return state with
        {
            SchemaVersion = state.SchemaVersion <= 0 ? LightDroidState.CurrentSchemaVersion : state.SchemaVersion,
            Devices = devices,
            Runtimes = runtimes
        };
    }

    private async Task WriteUnsafeAsync(LightDroidState state, CancellationToken cancellationToken)
    {
        var directory = Path.GetDirectoryName(_statePath)!;
        Directory.CreateDirectory(directory);
        var temporaryPath = $"{_statePath}.{Guid.NewGuid():N}.tmp";

        try
        {
            await using (var stream = new FileStream(
                temporaryPath,
                FileMode.CreateNew,
                FileAccess.Write,
                FileShare.None,
                64 * 1024,
                FileOptions.WriteThrough | FileOptions.Asynchronous))
            {
                await JsonSerializer.SerializeAsync(stream, state, JsonOptions, cancellationToken);
                await stream.FlushAsync(cancellationToken);
            }

            if (File.Exists(_statePath))
            {
                try { File.Copy(_statePath, _backupPath, overwrite: true); } catch { }
            }

            for (var attempt = 0; ; attempt++)
            {
                try
                {
                    File.Move(temporaryPath, _statePath, overwrite: true);
                    break;
                }
                catch (Exception ex) when (IsSharingViolation(ex) && attempt < 8)
                {
                    await Task.Delay(40 * (attempt + 1), cancellationToken);
                }
            }

            _cachedState = state;
            Volatile.Write(ref _cachedLastWriteTicks, File.GetLastWriteTimeUtc(_statePath).Ticks);
        }
        finally
        {
            try
            {
                if (File.Exists(temporaryPath))
                {
                    File.Delete(temporaryPath);
                }
            }
            catch
            {
            }
        }
    }

    private static void TryQuarantineCorruptFile(string path)
    {
        try
        {
            var corruptPath = $"{path}.corrupt-{DateTimeOffset.UtcNow:yyyyMMdd-HHmmssfff}";
            File.Move(path, corruptPath, overwrite: true);
        }
        catch
        {
        }
    }

    private static bool IsSharingViolation(Exception ex)
    {
        if (ex is UnauthorizedAccessException)
        {
            return true;
        }
        if (ex is IOException ioEx)
        {
            var hr = ioEx.HResult & 0xFFFF;
            return hr is 0x0005 or 0x0020 or 0x0021;
        }
        return false;
    }
}

public sealed class SecretProtector
{
    private readonly StateStore _store;
    private readonly string? _managementTokenPath;
    private readonly SemaphoreSlim _managementTokenGate = new(1, 1);

    public SecretProtector(StateStore store, IOptions<LightDroidOptions>? options = null)
    {
        _store = store;
        if (options is not null && !string.IsNullOrWhiteSpace(options.Value.DataRoot))
        {
            _managementTokenPath = Path.Combine(options.Value.DataRoot, "management-token.dpapi");
        }
    }

    public static (string Plaintext, string Protected) CreateForDevice(string deviceId)
    {
        var tokenBytes = RandomNumberGenerator.GetBytes(32);
        var plaintext = Convert.ToBase64String(tokenBytes);
        CryptographicOperations.ZeroMemory(tokenBytes);
        var clearBytes = Encoding.UTF8.GetBytes(plaintext);
        try
        {
            var protectedBytes = ProtectedData.Protect(
                clearBytes,
                Encoding.UTF8.GetBytes(deviceId),
                DataProtectionScope.CurrentUser);
            return (plaintext, Convert.ToBase64String(protectedBytes));
        }
        finally
        {
            CryptographicOperations.ZeroMemory(clearBytes);
        }
    }

    public static string UnprotectForDevice(string deviceId, string protectedValue)
    {
        var clearBytes = ProtectedData.Unprotect(
            Convert.FromBase64String(protectedValue),
            Encoding.UTF8.GetBytes(deviceId),
            DataProtectionScope.CurrentUser);
        try
        {
            return Encoding.UTF8.GetString(clearBytes);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(clearBytes);
        }
    }

    public async Task<bool> AuthorizeManagementAsync(
        string authorizationHeader,
        CancellationToken cancellationToken)
    {
        const string prefix = "Bearer ";
        if (string.IsNullOrWhiteSpace(_managementTokenPath) ||
            !authorizationHeader.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var expected = await GetOrCreateManagementTokenAsync(cancellationToken);
        if (string.IsNullOrEmpty(expected))
        {
            return false;
        }

        var supplied = authorizationHeader[prefix.Length..].Trim();
        return FixedTimeTextEquals(expected, supplied);
    }

    private async Task<string?> GetOrCreateManagementTokenAsync(CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(_managementTokenPath))
        {
            return null;
        }

        await _managementTokenGate.WaitAsync(cancellationToken);
        try
        {
            const string entropyKey = "lightdroid-management-api";
            if (File.Exists(_managementTokenPath))
            {
                try
                {
                    var protectedValue = (await File.ReadAllTextAsync(_managementTokenPath, cancellationToken)).Trim();
                    return UnprotectForDevice(entropyKey, protectedValue);
                }
                catch (Exception ex) when (ex is CryptographicException or FormatException or IOException)
                {
                    return null;
                }
            }

            Directory.CreateDirectory(Path.GetDirectoryName(_managementTokenPath)!);
            var (plaintext, protectedToken) = CreateForDevice(entropyKey);
            await File.WriteAllTextAsync(_managementTokenPath, protectedToken, Encoding.UTF8, cancellationToken);
            return plaintext;
        }
        finally
        {
            _managementTokenGate.Release();
        }
    }

    public async Task<bool> AuthorizeAsync(
        string deviceId,
        string authorizationHeader,
        CancellationToken cancellationToken)
    {
        const string prefix = "Bearer ";
        if (!authorizationHeader.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var state = await _store.ReadAsync(cancellationToken);
        var device = state.Devices.FirstOrDefault(item => string.Equals(item.Id, deviceId, StringComparison.OrdinalIgnoreCase));
        if (device is null)
        {
            return false;
        }

        string expected;
        try
        {
            expected = UnprotectForDevice(device.Id, device.ProtectedAgentToken);
        }
        catch (Exception exception) when (exception is CryptographicException or FormatException)
        {
            return false;
        }
        var supplied = authorizationHeader[prefix.Length..].Trim();
        return FixedTimeTextEquals(expected, supplied);
    }

    private static bool FixedTimeTextEquals(string left, string right)
    {
        var leftBytes = Encoding.UTF8.GetBytes(left);
        var rightBytes = Encoding.UTF8.GetBytes(right);
        try
        {
            return leftBytes.Length == rightBytes.Length &&
                CryptographicOperations.FixedTimeEquals(leftBytes, rightBytes);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(leftBytes);
            CryptographicOperations.ZeroMemory(rightBytes);
        }
    }
}

public sealed record ProcessResult(
    int ExitCode,
    bool TimedOut,
    TimeSpan Duration,
    string StandardOutput,
    string StandardError)
{
    public bool Success => ExitCode == 0 && !TimedOut;
}

public sealed record StartedProcess(
    int ProcessId,
    DateTimeOffset ProcessStartedAt,
    string StandardOutputPath,
    string StandardErrorPath);

public class ProcessRunner
{
    private static readonly TimeSpan PipeDrainTimeout = TimeSpan.FromSeconds(3);

    public virtual async Task<ProcessResult> RunAsync(
        string fileName,
        IReadOnlyList<string> arguments,
        IReadOnlyDictionary<string, string?>? environment,
        TimeSpan timeout,
        CancellationToken cancellationToken,
        string? standardInput = null)
    {
        if (timeout <= TimeSpan.Zero)
        {
            timeout = TimeSpan.FromMilliseconds(1);
        }

        var start = Stopwatch.GetTimestamp();
        using var process = CreateProcess(fileName, arguments, environment, redirectOutput: true);
        process.Start();

        var stdoutTask = process.StandardOutput.ReadToEndAsync(CancellationToken.None);
        var stderrTask = process.StandardError.ReadToEndAsync(CancellationToken.None);
        var timedOut = false;
        using var timeoutSource = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeoutSource.CancelAfter(timeout);

        try
        {
            if (standardInput is not null)
            {
                await process.StandardInput.WriteAsync(standardInput.AsMemory(), timeoutSource.Token);
                process.StandardInput.Close();
            }

            await process.WaitForExitAsync(timeoutSource.Token);
        }
        catch (OperationCanceledException)
        {
            timedOut = !cancellationToken.IsCancellationRequested;
            TryKill(process);
            try { await process.WaitForExitAsync(CancellationToken.None).WaitAsync(PipeDrainTimeout); } catch { }
            if (!timedOut)
            {
                ObserveInBackground(stdoutTask);
                ObserveInBackground(stderrTask);
                throw;
            }
        }
        catch
        {
            TryKill(process);
            ObserveInBackground(stdoutTask);
            ObserveInBackground(stderrTask);
            throw;
        }

        var stdout = await AwaitPipeAsync(stdoutTask);
        var stderr = await AwaitPipeAsync(stderrTask);
        return new ProcessResult(
            process.HasExited ? process.ExitCode : -1,
            timedOut,
            Stopwatch.GetElapsedTime(start),
            stdout,
            stderr);
    }

    public virtual async Task<byte[]?> RunBinaryAsync(
        string fileName,
        IReadOnlyList<string> arguments,
        IReadOnlyDictionary<string, string?>? environment,
        TimeSpan timeout,
        CancellationToken cancellationToken)
    {
        if (timeout <= TimeSpan.Zero)
        {
            timeout = TimeSpan.FromMilliseconds(1);
        }

        using var process = CreateProcess(fileName, arguments, environment, redirectOutput: true);
        process.Start();
        await using var buffer = new MemoryStream();
        var copyTask = process.StandardOutput.BaseStream.CopyToAsync(buffer, CancellationToken.None);
        var errorTask = process.StandardError.ReadToEndAsync(CancellationToken.None);
        using var timeoutSource = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeoutSource.CancelAfter(timeout);
        try
        {
            await process.WaitForExitAsync(timeoutSource.Token);
            await copyTask.WaitAsync(PipeDrainTimeout);
        }
        catch (Exception ex) when (ex is OperationCanceledException or TimeoutException)
        {
            TryKill(process);
            try { await process.WaitForExitAsync(CancellationToken.None).WaitAsync(PipeDrainTimeout); } catch { }
            ObserveInBackground(copyTask);
            ObserveInBackground(errorTask);
            if (cancellationToken.IsCancellationRequested)
            {
                throw;
            }
            return null;
        }

        _ = await AwaitPipeAsync(errorTask);
        return process.HasExited && process.ExitCode == 0 ? buffer.ToArray() : null;
    }

    private static async Task<string> AwaitPipeAsync(Task<string> task)
    {
        try
        {
            return await task.WaitAsync(PipeDrainTimeout);
        }
        catch (TimeoutException)
        {
            ObserveInBackground(task);
            return string.Empty;
        }
        catch
        {
            return string.Empty;
        }
    }

    private static void ObserveInBackground(Task task)
    {
        _ = task.ContinueWith(
            static t => _ = t.Exception,
            CancellationToken.None,
            TaskContinuationOptions.OnlyOnFaulted | TaskContinuationOptions.ExecuteSynchronously,
            TaskScheduler.Default);
    }

    private readonly JobObjectManager? _jobObjects;

    public ProcessRunner(JobObjectManager? jobObjects = null)
    {
        _jobObjects = jobObjects;
    }

    public virtual StartedProcess StartLongRunning(
        string fileName,
        IReadOnlyList<string> arguments,
        IReadOnlyDictionary<string, string?>? environment,
        string stdoutPath,
        string stderrPath,
        string? instanceKey = null)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(stdoutPath)!);

        if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            if (TryStartNativeOnDesktop(fileName, arguments, environment, stdoutPath, stderrPath, instanceKey, out var nativeStarted))
            {
                return nativeStarted!;
            }
        }

        var startInfo = new ProcessStartInfo(fileName)
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (var argument in arguments)
        {
            startInfo.ArgumentList.Add(argument);
        }
        ApplyEnvironment(startInfo, environment);

        var process = new Process { StartInfo = startInfo, EnableRaisingEvents = true };
        process.Exited += (_, _) =>
        {
            try { process.Dispose(); } catch { }
        };
        try
        {
            process.Start();
            if (!string.IsNullOrEmpty(instanceKey) && _jobObjects is not null)
            {
                _jobObjects.AssignProcess(instanceKey, process);
            }
            _ = DrainAsync(process.StandardOutput, stdoutPath);
            _ = DrainAsync(process.StandardError, stderrPath);
            var processStartedAt = new DateTimeOffset(process.StartTime.ToUniversalTime(), TimeSpan.Zero);
            return new StartedProcess(process.Id, processStartedAt, stdoutPath, stderrPath);
        }
        catch
        {
            TryKill(process);
            try { process.Dispose(); } catch { }
            throw;
        }
    }

    public virtual bool IsProcessRunning(int processId)
    {
        try
        {
            using var process = Process.GetProcessById(processId);
            return !process.HasExited;
        }
        catch (Exception exception) when (exception is ArgumentException or InvalidOperationException or System.ComponentModel.Win32Exception)
        {
            return false;
        }
    }

    public virtual bool IsExpectedProcess(
        int processId,
        string expectedExecutablePath,
        DateTimeOffset expectedStartedAt)
    {
        try
        {
            using var process = Process.GetProcessById(processId);
            if (process.HasExited || process.MainModule?.FileName is not { } actualPath)
            {
                return false;
            }

            var actualStartedAt = new DateTimeOffset(process.StartTime.ToUniversalTime(), TimeSpan.Zero);
            return string.Equals(
                    Path.GetFullPath(actualPath),
                    Path.GetFullPath(expectedExecutablePath),
                    StringComparison.OrdinalIgnoreCase) &&
                Math.Abs((actualStartedAt - expectedStartedAt).TotalMilliseconds) <= 1000;
        }
        catch (Exception exception) when (exception is ArgumentException or InvalidOperationException or System.ComponentModel.Win32Exception)
        {
            return false;
        }
    }

    public virtual bool KillProcessTree(int processId)
    {
        try
        {
            using var process = Process.GetProcessById(processId);
            TryKill(process);
            return true;
        }
        catch (Exception exception) when (exception is ArgumentException or InvalidOperationException or System.ComponentModel.Win32Exception)
        {
            return false;
        }
    }

    public virtual void KillChildrenOf(int parentProcessId)
    {
        try
        {
            var snapshot = ProcessTreeHelper.CreateToolhelp32Snapshot(0x00000002 /* TH32CS_SNAPPROCESS */, 0);
            if (snapshot == IntPtr.Zero || snapshot == new IntPtr(-1))
            {
                return;
            }

            try
            {
                var entry = new ProcessTreeHelper.PROCESSENTRY32 { dwSize = (uint)Marshal.SizeOf<ProcessTreeHelper.PROCESSENTRY32>() };
                if (ProcessTreeHelper.Process32First(snapshot, ref entry))
                {
                    do
                    {
                        if (entry.th32ParentProcessID == (uint)parentProcessId)
                        {
                            try
                            {
                                using var child = Process.GetProcessById((int)entry.th32ProcessID);
                                TryKill(child);
                            }
                            catch
                            {
                            }
                        }
                    } while (ProcessTreeHelper.Process32Next(snapshot, ref entry));
                }
            }
            finally
            {
                ProcessTreeHelper.CloseHandle(snapshot);
            }
        }
        catch
        {
        }
    }

    private static Process CreateProcess(
        string fileName,
        IReadOnlyList<string> arguments,
        IReadOnlyDictionary<string, string?>? environment,
        bool redirectOutput)
    {
        var startInfo = new ProcessStartInfo(fileName)
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardInput = true,
            RedirectStandardOutput = redirectOutput,
            RedirectStandardError = redirectOutput
        };
        foreach (var argument in arguments)
        {
            startInfo.ArgumentList.Add(argument);
        }
        ApplyEnvironment(startInfo, environment);
        return new Process { StartInfo = startInfo };
    }

    private static void ApplyEnvironment(
        ProcessStartInfo startInfo,
        IReadOnlyDictionary<string, string?>? environment)
    {
        if (environment is null)
        {
            return;
        }

        foreach (var item in environment)
        {
            startInfo.Environment[item.Key] = item.Value;
        }
    }

    private static async Task DrainAsync(StreamReader reader, string path)
    {
        try
        {
            await using var writer = new StreamWriter(
                new FileStream(path, FileMode.Append, FileAccess.Write, FileShare.ReadWrite),
                Encoding.UTF8)
            {
                AutoFlush = true
            };

            while (await reader.ReadLineAsync() is { } line)
            {
                await writer.WriteLineAsync(line);
            }
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"[ProcessRunner] Log drain error for '{path}': {ex.Message}");
            try
            {
                while (await reader.ReadLineAsync() is not null)
                {
                }
            }
            catch
            {
            }
        }
    }

    private static void TryKill(Process process)
    {
        try
        {
            if (!process.HasExited)
            {
                process.Kill(entireProcessTree: true);
            }
        }
        catch (Exception ex) when (ex is InvalidOperationException or System.ComponentModel.Win32Exception or AggregateException or NotSupportedException)
        {
            // Process exited between the check and kill, or partial child termination failed.
        }
    }

    private bool TryStartNativeOnDesktop(
        string fileName,
        IReadOnlyList<string> arguments,
        IReadOnlyDictionary<string, string?>? environment,
        string stdoutPath,
        string stderrPath,
        string? instanceKey,
        out StartedProcess? started)
    {
        started = null;
        var sa = new SECURITY_ATTRIBUTES
        {
            nLength = Marshal.SizeOf<SECURITY_ATTRIBUTES>(),
            bInheritHandle = true
        };

        const uint GENERIC_WRITE = 0x40000000;
        const uint FILE_SHARE_READ = 1;
        const uint FILE_SHARE_WRITE = 2;
        const uint CREATE_ALWAYS = 2;
        const uint FILE_ATTRIBUTE_NORMAL = 0x80;
        var invalidHandle = new IntPtr(-1);

        var hOut = CreateFile(stdoutPath, GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, ref sa, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero);
        if (hOut == IntPtr.Zero || hOut == invalidHandle)
        {
            Console.Error.WriteLine($"[ProcessRunner] CreateFile failed for stdout '{stdoutPath}' (Win32 {Marshal.GetLastPInvokeError()}). Falling back to Process.Start.");
            return false;
        }

        var hErr = CreateFile(stderrPath, GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, ref sa, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero);
        if (hErr == IntPtr.Zero || hErr == invalidHandle)
        {
            CloseHandle(hOut);
            Console.Error.WriteLine($"[ProcessRunner] CreateFile failed for stderr '{stderrPath}' (Win32 {Marshal.GetLastPInvokeError()}). Falling back to Process.Start.");
            return false;
        }

        try
        {
            var si = new STARTUPINFO
            {
                cb = Marshal.SizeOf<STARTUPINFO>(),
                lpDesktop = @"WinSta0\Default",
                dwFlags = 0x00000100, // STARTF_USESTDHANDLES
                hStdOutput = hOut,
                hStdError = hErr,
                hStdInput = IntPtr.Zero
            };

            var cmdLine = EscapeArgument(fileName) + (arguments.Count > 0 ? " " + string.Join(" ", arguments.Select(EscapeArgument)) : string.Empty);
            const uint CREATE_SUSPENDED = 0x00000004;
            const uint CREATE_NO_WINDOW = 0x08000000;
            const uint CREATE_UNICODE_ENVIRONMENT = 0x00000400;

            var envBytes = BuildEnvironmentBlock(environment);
            var pEnv = IntPtr.Zero;
            if (envBytes is not null)
            {
                pEnv = Marshal.AllocHGlobal(envBytes.Length);
                Marshal.Copy(envBytes, 0, pEnv, envBytes.Length);
            }

            try
            {
                var flags = CREATE_SUSPENDED | CREATE_NO_WINDOW | (pEnv != IntPtr.Zero ? CREATE_UNICODE_ENVIRONMENT : 0);
                if (!CreateProcess(null, cmdLine, IntPtr.Zero, IntPtr.Zero, true, flags, pEnv, null, ref si, out var pi))
                {
                    Console.Error.WriteLine($"[ProcessRunner] CreateProcess failed (Win32 {Marshal.GetLastPInvokeError()}). Falling back to Process.Start.");
                    return false;
                }

                // Process is now created: never fall back to a second Process.Start on post-creation errors.
                try
                {
                    if (!string.IsNullOrEmpty(instanceKey) && _jobObjects is not null)
                    {
                        _jobObjects.AssignProcessHandle(instanceKey, pi.hProcess);
                    }

                    if (ResumeThread(pi.hThread) == uint.MaxValue)
                    {
                        var resumeErr = Marshal.GetLastPInvokeError();
                        TerminateProcess(pi.hProcess, 1);
                        throw new System.ComponentModel.Win32Exception(resumeErr);
                    }

                    var processStartedAt = DateTimeOffset.UtcNow;
                    try
                    {
                        using var proc = Process.GetProcessById(pi.dwProcessId);
                        processStartedAt = new DateTimeOffset(proc.StartTime.ToUniversalTime(), TimeSpan.Zero);
                    }
                    catch
                    {
                    }

                    started = new StartedProcess(pi.dwProcessId, processStartedAt, stdoutPath, stderrPath);
                    return true;
                }
                catch
                {
                    TerminateProcess(pi.hProcess, 1);
                    throw;
                }
                finally
                {
                    CloseHandle(pi.hProcess);
                    CloseHandle(pi.hThread);
                }
            }
            finally
            {
                if (pEnv != IntPtr.Zero)
                {
                    Marshal.FreeHGlobal(pEnv);
                }
            }
        }
        finally
        {
            if (hOut != IntPtr.Zero && hOut != invalidHandle) CloseHandle(hOut);
            if (hErr != IntPtr.Zero && hErr != invalidHandle) CloseHandle(hErr);
        }
    }

    private static string EscapeArgument(string argument)
    {
        if (string.IsNullOrEmpty(argument))
        {
            return "\"\"";
        }

        if (!argument.Contains(' ') && !argument.Contains('\t') && !argument.Contains('\"'))
        {
            return argument;
        }

        var sb = new StringBuilder();
        sb.Append('\"');
        for (var i = 0; i < argument.Length; i++)
        {
            var backslashCount = 0;
            while (i < argument.Length && argument[i] == '\\')
            {
                backslashCount++;
                i++;
            }

            if (i == argument.Length)
            {
                sb.Append('\\', backslashCount * 2);
                break;
            }

            if (argument[i] == '\"')
            {
                sb.Append('\\', backslashCount * 2 + 1);
                sb.Append('\"');
            }
            else
            {
                sb.Append('\\', backslashCount);
                sb.Append(argument[i]);
            }
        }
        sb.Append('\"');
        return sb.ToString();
    }

    private static byte[]? BuildEnvironmentBlock(IReadOnlyDictionary<string, string?>? environment)
    {
        if (environment is null || environment.Count == 0)
        {
            return null;
        }

        var currentEnv = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (System.Collections.DictionaryEntry entry in Environment.GetEnvironmentVariables())
        {
            if (entry.Key is string key && entry.Value is string val)
            {
                currentEnv[key] = val;
            }
        }

        foreach (var item in environment)
        {
            if (item.Value is null)
            {
                currentEnv.Remove(item.Key);
            }
            else
            {
                currentEnv[item.Key] = item.Value;
            }
        }

        var sb = new StringBuilder();
        foreach (var kvp in currentEnv.OrderBy(k => k.Key, StringComparer.OrdinalIgnoreCase))
        {
            sb.Append(kvp.Key).Append('=').Append(kvp.Value).Append('\0');
        }
        sb.Append('\0');
        return Encoding.Unicode.GetBytes(sb.ToString());
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct STARTUPINFO
    {
        public int cb;
        public string lpReserved;
        public string lpDesktop;
        public string lpTitle;
        public int dwX;
        public int dwY;
        public int dwXSize;
        public int dwYSize;
        public int dwXCountChars;
        public int dwYCountChars;
        public int dwFillAttribute;
        public int dwFlags;
        public short wShowWindow;
        public short cbReserved2;
        public IntPtr lpReserved2;
        public IntPtr hStdInput;
        public IntPtr hStdOutput;
        public IntPtr hStdError;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct PROCESS_INFORMATION
    {
        public IntPtr hProcess;
        public IntPtr hThread;
        public int dwProcessId;
        public int dwThreadId;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct SECURITY_ATTRIBUTES
    {
        public int nLength;
        public IntPtr lpSecurityDescriptor;
        [MarshalAs(UnmanagedType.Bool)]
        public bool bInheritHandle;
    }

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CreateProcess(
        string? lpApplicationName,
        string lpCommandLine,
        IntPtr lpProcessAttributes,
        IntPtr lpThreadAttributes,
        [MarshalAs(UnmanagedType.Bool)] bool bInheritHandles,
        uint dwCreationFlags,
        IntPtr lpEnvironment,
        string? lpCurrentDirectory,
        ref STARTUPINFO lpStartupInfo,
        out PROCESS_INFORMATION lpProcessInformation);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr CreateFile(
        string lpFileName,
        uint dwDesiredAccess,
        uint dwShareMode,
        ref SECURITY_ATTRIBUTES lpSecurityAttributes,
        uint dwCreationDisposition,
        uint dwFlagsAndAttributes,
        IntPtr hTemplateFile);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint ResumeThread(IntPtr hThread);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool TerminateProcess(IntPtr hProcess, uint uExitCode);

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CloseHandle(IntPtr handle);
}

public sealed class JsonlAuditLog
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);
    private readonly SemaphoreSlim _gate = new(1, 1);
    private readonly string _path;

    public JsonlAuditLog(IOptions<LightDroidOptions> options)
    {
        _path = Path.Combine(options.Value.DataRoot, "logs", "operations.jsonl");
    }

    public async Task WriteAsync(string eventName, object data, CancellationToken cancellationToken = default)
    {
        await _gate.WaitAsync(cancellationToken);
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
            var line = JsonSerializer.Serialize(new
            {
                timestamp = DateTimeOffset.UtcNow,
                eventName,
                data
            }, JsonOptions);
            await File.AppendAllTextAsync(_path, line + Environment.NewLine, Encoding.UTF8, cancellationToken);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Console.Error.WriteLine($"[JsonlAuditLog] Failed to write audit event '{eventName}': {ex.Message}");
        }
        finally
        {
            _gate.Release();
        }
    }
}

public interface IHostMemoryProbe
{
    HostMemorySnapshot GetSnapshot();
}

public sealed record HostMemorySnapshot(ulong AvailablePhysicalBytes, ulong CommitUsedBytes, ulong CommitLimitBytes)
{
    public bool IsAvailable => CommitLimitBytes > 0 && CommitUsedBytes <= CommitLimitBytes;
    public double? CommitUsedPercent => IsAvailable ? 100d * CommitUsedBytes / CommitLimitBytes : null;
}

public sealed class WindowsHostMemoryProbe : IHostMemoryProbe
{
    public HostMemorySnapshot GetSnapshot()
    {
        var status = new PerformanceInformation();
        if (!GetPerformanceInfo(status, status.Size) || status.PageSize == 0)
        {
            return new HostMemorySnapshot(0, 0, 0);
        }

        var pageSize = (ulong)status.PageSize;
        return new HostMemorySnapshot(
            checked((ulong)status.PhysicalAvailable * pageSize),
            checked((ulong)status.CommitTotal * pageSize),
            checked((ulong)status.CommitLimit * pageSize));
    }

    // All SIZE_T memory fields are page counts; use PageSize for bytes.
    // https://learn.microsoft.com/en-us/windows/win32/api/psapi/ns-psapi-performance_information
    [DllImport("psapi.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetPerformanceInfo([In, Out] PerformanceInformation buffer, uint size);

    [StructLayout(LayoutKind.Sequential)]
    private sealed class PerformanceInformation
    {
        public uint Size = (uint)Marshal.SizeOf<PerformanceInformation>();
        public nuint CommitTotal;
        public nuint CommitLimit;
        public nuint CommitPeak;
        public nuint PhysicalTotal;
        public nuint PhysicalAvailable;
        public nuint SystemCache;
        public nuint KernelTotal;
        public nuint KernelPaged;
        public nuint KernelNonpaged;
        public nuint PageSize;
        public uint HandleCount;
        public uint ProcessCount;
        public uint ThreadCount;
    }
}

public sealed record AdmissionDecision(bool Allowed, ulong AvailableBytes, ulong RequiredBytes, string Reason)
{
    public ulong CommitUsedBytes { get; init; }
    public ulong CommitLimitBytes { get; init; }
    public ulong RequiredCommitBytes { get; init; }
}

public sealed class MemoryAdmission
{
    private readonly IHostMemoryProbe _memory;
    private readonly LightDroidOptions _options;

    public MemoryAdmission(IHostMemoryProbe memory, IOptions<LightDroidOptions> options)
    {
        _memory = memory;
        _options = options.Value;
    }

    public AdmissionDecision Evaluate(int deviceMemoryMb)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(deviceMemoryMb);
        var snapshot = _memory.GetSnapshot();
        var launchMb = checked((long)deviceMemoryMb + Math.Max(0, _options.EmulatorOverheadMb));
        var requiredCommit = checked((ulong)launchMb * 1024UL * 1024UL);
        var required = checked(requiredCommit + (ulong)Math.Max(2048, _options.MinimumHostReserveMb) * 1024UL * 1024UL);
        var commitReserve = (ulong)Math.Max(2048, _options.MinimumCommitReserveMb) * 1024UL * 1024UL;
        var reason = !snapshot.IsAvailable ? "memory-metrics-unavailable"
            : snapshot.AvailablePhysicalBytes < required ? "insufficient-memory"
            : (decimal)snapshot.CommitUsedBytes + commitReserve > snapshot.CommitLimitBytes ? "commit-pressure"
            : (decimal)snapshot.CommitUsedBytes + requiredCommit + commitReserve > snapshot.CommitLimitBytes ? "insufficient-commit-headroom"
            : "sufficient-memory";
        return new AdmissionDecision(reason == "sufficient-memory", snapshot.AvailablePhysicalBytes, required, reason)
        {
            CommitUsedBytes = snapshot.CommitUsedBytes,
            CommitLimitBytes = snapshot.CommitLimitBytes,
            RequiredCommitBytes = requiredCommit
        };
    }
}

public sealed class JobObjectManager : IDisposable
{
    private const int JobObjectExtendedLimitInformation = 9;
    private const uint JobObjectLimitKillOnJobClose = 0x00002000;

    private readonly object _sync = new();
    private readonly Dictionary<string, IntPtr> _jobs = new(StringComparer.OrdinalIgnoreCase);
    private bool _disposed;

    public void AssignProcess(string instanceKey, Process process)
    {
        if (process.HasExited)
        {
            return;
        }

        try
        {
            AssignProcessHandle(instanceKey, process.Handle);
        }
        catch (Exception ex) when (ex is InvalidOperationException or System.ComponentModel.Win32Exception)
        {
            // Process may have exited before assignment.
        }
    }

    internal void AssignProcessHandle(string instanceKey, IntPtr processHandle)
    {
        if (processHandle == IntPtr.Zero)
        {
            return;
        }

        lock (_sync)
        {
            if (_disposed)
            {
                return;
            }

            if (!_jobs.TryGetValue(instanceKey, out var hJob) || hJob == IntPtr.Zero)
            {
                hJob = CreateJobWithKillOnClose();
                if (hJob == IntPtr.Zero)
                {
                    Console.Error.WriteLine($"[JobObjectManager] CreateJobObject failed for '{instanceKey}' (Win32 {Marshal.GetLastPInvokeError()}).");
                    return;
                }
                _jobs[instanceKey] = hJob;
            }

            if (!AssignProcessToJobObject(hJob, processHandle))
            {
                Console.Error.WriteLine($"[JobObjectManager] AssignProcessToJobObject failed for '{instanceKey}' (Win32 {Marshal.GetLastPInvokeError()}).");
            }
        }
    }

    public void TerminateAndRemove(string instanceKey)
    {
        IntPtr hJob;
        lock (_sync)
        {
            if (!_jobs.Remove(instanceKey, out hJob) || hJob == IntPtr.Zero)
            {
                return;
            }
        }

        if (!TerminateJobObject(hJob, 1))
        {
            Console.Error.WriteLine($"[JobObjectManager] TerminateJobObject failed for '{instanceKey}' (Win32 {Marshal.GetLastPInvokeError()}).");
        }
        CloseHandle(hJob);
    }

    public void Dispose()
    {
        IntPtr[] handles;
        lock (_sync)
        {
            if (_disposed)
            {
                return;
            }
            _disposed = true;
            handles = _jobs.Values.Where(h => h != IntPtr.Zero).ToArray();
            _jobs.Clear();
        }

        foreach (var hJob in handles)
        {
            _ = TerminateJobObject(hJob, 1);
            _ = CloseHandle(hJob);
        }
    }

    private static IntPtr CreateJobWithKillOnClose()
    {
        var hJob = CreateJobObject(IntPtr.Zero, null);
        if (hJob == IntPtr.Zero)
        {
            return IntPtr.Zero;
        }

        var info = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION
        {
            BasicLimitInformation = new JOBOBJECT_BASIC_LIMIT_INFORMATION
            {
                LimitFlags = JobObjectLimitKillOnJobClose
            }
        };
        var length = Marshal.SizeOf<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>();
        var ptr = Marshal.AllocHGlobal(length);
        try
        {
            Marshal.StructureToPtr(info, ptr, false);
            if (!SetInformationJobObject(hJob, JobObjectExtendedLimitInformation, ptr, (uint)length))
            {
                Console.Error.WriteLine($"[JobObjectManager] SetInformationJobObject(KILL_ON_JOB_CLOSE) failed (Win32 {Marshal.GetLastPInvokeError()}).");
            }
        }
        finally
        {
            Marshal.FreeHGlobal(ptr);
        }

        return hJob;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateJobObject(IntPtr lpJobAttributes, string? lpName);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetInformationJobObject(IntPtr hJob, int JobObjectInformationClass, IntPtr lpJobObjectInformation, uint cbJobObjectInformationLength);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool AssignProcessToJobObject(IntPtr hJob, IntPtr hProcess);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool TerminateJobObject(IntPtr hJob, uint uExitCode);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CloseHandle(IntPtr hObject);

    [StructLayout(LayoutKind.Sequential)]
    private struct JOBOBJECT_BASIC_LIMIT_INFORMATION
    {
        public long PerProcessUserTimeLimit;
        public long PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize;
        public UIntPtr MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass;
        public uint SchedulingClass;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct IO_COUNTERS
    {
        public ulong ReadOperationCount;
        public ulong WriteOperationCount;
        public ulong OtherOperationCount;
        public ulong ReadTransferCount;
        public ulong WriteTransferCount;
        public ulong OtherTransferCount;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    {
        public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
        public IO_COUNTERS IoInfo;
        public UIntPtr ProcessMemoryLimit;
        public UIntPtr JobMemoryLimit;
        public UIntPtr PeakProcessMemoryLimit;
        public UIntPtr PeakJobMemoryLimit;
    }
}

internal static class ProcessTreeHelper
{
    [DllImport("kernel32.dll", SetLastError = true)]
    internal static extern IntPtr CreateToolhelp32Snapshot(uint dwFlags, uint th32ProcessID);

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool Process32First(IntPtr hSnapshot, ref PROCESSENTRY32 lppe);

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool Process32Next(IntPtr hSnapshot, ref PROCESSENTRY32 lppe);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool CloseHandle(IntPtr hObject);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    internal struct PROCESSENTRY32
    {
        public uint dwSize;
        public uint cntUsage;
        public uint th32ProcessID;
        public IntPtr th32DefaultHeapID;
        public uint th32ModuleID;
        public uint cntThreads;
        public uint th32ParentProcessID;
        public int pcPriClassBase;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)]
        public string szExeFile;
    }
}
