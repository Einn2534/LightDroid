using Microsoft.Extensions.Options;
using System.Collections.Concurrent;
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

    public StateStore(IOptions<LightDroidOptions> options)
    {
        _statePath = Path.Combine(options.Value.DataRoot, "state.json");
        Console.WriteLine($"[StateStore] Configured state path: {_statePath} (Exists: {File.Exists(_statePath)})");
    }

    public async Task<LightDroidState> ReadAsync(CancellationToken cancellationToken = default)
    {
        await _gate.WaitAsync(cancellationToken);
        try
        {
            return await ReadUnsafeAsync(cancellationToken);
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
            var next = update(await ReadUnsafeAsync(cancellationToken));
            await WriteUnsafeAsync(next, cancellationToken);
            return next;
        }
        finally
        {
            _gate.Release();
        }
    }

    private async Task<LightDroidState> ReadUnsafeAsync(CancellationToken cancellationToken)
    {
        if (!File.Exists(_statePath))
        {
            Console.WriteLine($"[StateStore] _statePath not found: {_statePath}");
            return new LightDroidState();
        }

        await using var stream = File.OpenRead(_statePath);
        var state = await JsonSerializer.DeserializeAsync<LightDroidState>(stream, JsonOptions, cancellationToken)
            ?? new LightDroidState();
        Console.WriteLine($"[StateStore] Read {state.Devices.Count} devices from {_statePath}");
        return state;
    }

    private async Task WriteUnsafeAsync(LightDroidState state, CancellationToken cancellationToken)
    {
        var directory = Path.GetDirectoryName(_statePath)!;
        Directory.CreateDirectory(directory);
        var temporaryPath = _statePath + ".tmp";

        await using (var stream = new FileStream(
            temporaryPath,
            FileMode.Create,
            FileAccess.Write,
            FileShare.None,
            64 * 1024,
            FileOptions.WriteThrough))
        {
            await JsonSerializer.SerializeAsync(stream, state, JsonOptions, cancellationToken);
            await stream.FlushAsync(cancellationToken);
        }

        File.Move(temporaryPath, _statePath, overwrite: true);
    }
}

public sealed class SecretProtector
{
    private readonly StateStore _store;

    public SecretProtector(StateStore store)
    {
        _store = store;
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
    public virtual async Task<ProcessResult> RunAsync(
        string fileName,
        IReadOnlyList<string> arguments,
        IReadOnlyDictionary<string, string?>? environment,
        TimeSpan timeout,
        CancellationToken cancellationToken,
        string? standardInput = null)
    {
        var start = Stopwatch.GetTimestamp();
        using var process = CreateProcess(fileName, arguments, environment, redirectOutput: true);
        process.Start();

        if (standardInput is not null)
        {
            try
            {
                await process.StandardInput.WriteAsync(standardInput.AsMemory(), cancellationToken);
                process.StandardInput.Close();
            }
            catch
            {
                TryKill(process);
                throw;
            }
        }

        var stdoutTask = process.StandardOutput.ReadToEndAsync(CancellationToken.None);
        var stderrTask = process.StandardError.ReadToEndAsync(CancellationToken.None);
        var timedOut = false;
        using var timeoutSource = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeoutSource.CancelAfter(timeout);
        try
        {
            await process.WaitForExitAsync(timeoutSource.Token);
        }
        catch (OperationCanceledException)
        {
            timedOut = !cancellationToken.IsCancellationRequested;
            TryKill(process);
            await process.WaitForExitAsync(CancellationToken.None);
            if (!timedOut)
            {
                throw;
            }
        }

        return new ProcessResult(
            process.HasExited ? process.ExitCode : -1,
            timedOut,
            Stopwatch.GetElapsedTime(start),
            await stdoutTask,
            await stderrTask);
    }

    public virtual async Task<byte[]?> RunBinaryAsync(
        string fileName,
        IReadOnlyList<string> arguments,
        IReadOnlyDictionary<string, string?>? environment,
        TimeSpan timeout,
        CancellationToken cancellationToken)
    {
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
            await copyTask;
        }
        catch (OperationCanceledException)
        {
            TryKill(process);
            await process.WaitForExitAsync(CancellationToken.None);
            await Task.WhenAll(copyTask, errorTask);
            if (cancellationToken.IsCancellationRequested)
            {
                throw;
            }
            return null;
        }

        _ = await errorTask;
        return process.ExitCode == 0 ? buffer.ToArray() : null;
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
            try
            {
                return StartNativeOnDesktop(fileName, arguments, environment, stdoutPath, stderrPath, instanceKey);
            }
            catch (Exception)
            {
                // Fall back to standard Process.Start if native Win32 CreateProcess cannot be used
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

    public virtual bool IsProcessRunning(int processId)
    {
        try
        {
            using var process = Process.GetProcessById(processId);
            return !process.HasExited;
        }
        catch (ArgumentException)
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
        catch (ArgumentException)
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

    private static void TryKill(Process process)
    {
        try
        {
            if (!process.HasExited)
            {
                process.Kill(entireProcessTree: true);
            }
        }
        catch (InvalidOperationException)
        {
            // Process exited between the check and kill.
        }
    }

    private StartedProcess StartNativeOnDesktop(
        string fileName,
        IReadOnlyList<string> arguments,
        IReadOnlyDictionary<string, string?>? environment,
        string stdoutPath,
        string stderrPath,
        string? instanceKey)
    {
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

        var hOut = CreateFile(stdoutPath, GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, ref sa, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero);
        var hErr = CreateFile(stderrPath, GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, ref sa, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero);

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
            var pi = new PROCESS_INFORMATION();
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
                var flags = CREATE_NO_WINDOW | (pEnv != IntPtr.Zero ? CREATE_UNICODE_ENVIRONMENT : 0);
                if (!CreateProcess(null, cmdLine, IntPtr.Zero, IntPtr.Zero, true, flags, pEnv, null, ref si, out pi))
                {
                    throw new System.ComponentModel.Win32Exception(Marshal.GetLastPInvokeError());
                }

                try
                {
                    if (!string.IsNullOrEmpty(instanceKey) && _jobObjects is not null)
                    {
                        using var proc = Process.GetProcessById(pi.dwProcessId);
                        _jobObjects.AssignProcess(instanceKey, proc);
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

                    return new StartedProcess(pi.dwProcessId, processStartedAt, stdoutPath, stderrPath);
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
            if (hOut != IntPtr.Zero && hOut != new IntPtr(-1)) CloseHandle(hOut);
            if (hErr != IntPtr.Zero && hErr != new IntPtr(-1)) CloseHandle(hErr);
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
    private readonly ConcurrentDictionary<string, IntPtr> _jobs = new(StringComparer.OrdinalIgnoreCase);

    public void AssignProcess(string instanceKey, Process process)
    {
        var hJob = _jobs.GetOrAdd(instanceKey, _ => CreateJobObject(IntPtr.Zero, null));

        if (hJob != IntPtr.Zero && !process.HasExited)
        {
            try
            {
                AssignProcessToJobObject(hJob, process.Handle);
            }
            catch
            {
                // Process may have exited before assignment.
            }
        }
    }

    public void TerminateAndRemove(string instanceKey)
    {
        if (_jobs.TryRemove(instanceKey, out var hJob) && hJob != IntPtr.Zero)
        {
            TerminateJobObject(hJob, 1);
            CloseHandle(hJob);
        }
    }

    public void Dispose()
    {
        foreach (var key in _jobs.Keys.ToArray())
        {
            if (_jobs.TryRemove(key, out var hJob) && hJob != IntPtr.Zero)
            {
                CloseHandle(hJob);
            }
        }
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateJobObject(IntPtr lpJobAttributes, string? lpName);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetInformationJobObject(IntPtr hJob, int JobObjectInformationClass, IntPtr lpJobObjectInformation, uint cbJobObjectInformationLength);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool AssignProcessToJobObject(IntPtr hJob, IntPtr hProcess);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool TerminateJobObject(IntPtr hJob, uint uExitCode);

    [DllImport("kernel32.dll", SetLastError = true)]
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
