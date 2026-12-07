using System.Runtime.InteropServices;
using System.Text;

namespace LightDroid;

public sealed record EmulatorWindowPlacement(
    string DeviceId,
    string AvdName,
    bool Success,
    string Outcome,
    long? WindowHandle,
    uint? WindowProcessId,
    string? WindowTitle,
    int? X,
    int? Y,
    int? Width,
    int? Height,
    string Message);

public sealed class EmulatorWindowManager
{
    private const uint SpiGetWorkArea = 0x0030;
    private const int SwRestore = 9;
    private const uint SwpNoActivate = 0x0010;
    private const uint SwpShowWindow = 0x0040;
    private static readonly nint HwndTopMost = new(-1);
    public static string LastDesktopDiag { get; private set; } = "";

    private readonly StateStore _store;
    private readonly JsonlAuditLog _audit;

    public EmulatorWindowManager(StateStore store, JsonlAuditLog audit)
    {
        _store = store;
        _audit = audit;
    }

    public async Task<IReadOnlyList<EmulatorWindowPlacement>> TileRunningGuiAsync(
        CancellationToken cancellationToken)
    {
        var state = await _store.ReadAsync(cancellationToken);
        var targets = state.Devices
            .Select(device => (Device: device, Runtime: GetRuntime(state, device.Id)))
            .Where(item =>
                item.Runtime.Status == DeviceStatus.Running &&
                item.Runtime.RequestedMode == EmulatorMode.Gui &&
                item.Runtime.ConsolePort.HasValue)
            .OrderBy(item => item.Runtime.ConsolePort)
            .ToArray();

        if (targets.Length == 0)
        {
            throw new LightDroidException(
                "No running GUI emulator windows are eligible for tiling.",
                StatusCodes.Status409Conflict);
        }

        var results = new List<EmulatorWindowPlacement>(targets.Length);
        Rect workArea = default;

        ExecuteOnInteractiveDesktop(() =>
        {
            if (!SystemParametersInfo(SpiGetWorkArea, 0, out workArea, 0))
            {
                throw new LightDroidException(
                    $"Windows work area could not be read (Win32 error {Marshal.GetLastPInvokeError()}).",
                    StatusCodes.Status500InternalServerError);
            }

            var windows = EnumerateVisibleWindows();
            Console.WriteLine($"[WindowManager] WorkArea: {workArea.Left},{workArea.Top} -> {workArea.Right},{workArea.Bottom}. Found {windows.Count} total windows.");
            var width = workArea.Right - workArea.Left;
            var height = workArea.Bottom - workArea.Top;
            var columns = targets.Length switch
            {
                1 => 1,
                2 => 2,
                3 or 4 => 2,
                _ => Math.Clamp((int)Math.Ceiling(Math.Sqrt(targets.Length)), 2, targets.Length)
            };
            var rows = (int)Math.Ceiling(targets.Length / (double)columns);
            var cellWidth = Math.Max(1, width / columns);
            var cellHeight = Math.Max(1, height / rows);

            for (var index = 0; index < targets.Length; index++)
            {
                cancellationToken.ThrowIfCancellationRequested();
                var target = targets[index];
                var expectedTitle = $"Android Emulator - {target.Device.AvdName}:{target.Runtime.ConsolePort}";
                Console.WriteLine($"[WindowManager] Target {index}: DeviceId={target.Device.Id}, expectedTitle='{expectedTitle}', AvdName='{target.Device.AvdName}', Port={target.Runtime.ConsolePort}");
                foreach (var w in windows)
                {
                    if (w.Title.Contains("Emulator", StringComparison.OrdinalIgnoreCase) || w.Title.Contains("lightdroid", StringComparison.OrdinalIgnoreCase))
                    {
                        Console.WriteLine($"[WindowManager] Detected candidate window: '{w.Title}' HWND={w.Handle} PID={w.ProcessId}");
                    }
                }

                var matches = windows
                    .Where(window => string.Equals(window.Title, expectedTitle, StringComparison.OrdinalIgnoreCase) ||
                                     window.Title.Contains(target.Device.AvdName, StringComparison.OrdinalIgnoreCase))
                    .ToArray();
                if (matches.Length > 1)
                {
                    var exact = matches.Where(window => string.Equals(window.Title, expectedTitle, StringComparison.OrdinalIgnoreCase)).ToArray();
                    if (exact.Length == 1)
                    {
                        matches = exact;
                    }
                }
                Console.WriteLine($"[WindowManager] Matches count: {matches.Length}");

                if (matches.Length != 1)
                {
                    results.Add(new EmulatorWindowPlacement(
                        target.Device.Id,
                        target.Device.AvdName,
                        false,
                        matches.Length == 0 ? "not-found" : "ambiguous",
                        null,
                        null,
                        null,
                        null,
                        null,
                        null,
                        null,
                        matches.Length == 0
                            ? $"The exact emulator window '{expectedTitle}' was not found."
                            : $"More than one exact emulator window matched '{expectedTitle}'."));
                    continue;
                }

                var row = index / columns;
                var column = index % columns;
                var x = workArea.Left + (column * cellWidth);
                var y = workArea.Top + (row * cellHeight);
                var tileWidth = column == columns - 1 ? workArea.Right - x : cellWidth;
                var tileHeight = row == rows - 1 ? workArea.Bottom - y : cellHeight;
                var window = matches[0];
                _ = ShowWindow(window.Handle, SwRestore);
                ForceForeground(window.Handle);
                if (!SetWindowPos(
                    window.Handle,
                    HwndTopMost,
                    x,
                    y,
                    tileWidth,
                    tileHeight,
                    SwpShowWindow))
                {
                    var error = Marshal.GetLastPInvokeError();
                    results.Add(new EmulatorWindowPlacement(
                        target.Device.Id,
                        target.Device.AvdName,
                        false,
                        "move-failed",
                        window.Handle.ToInt64(),
                        window.ProcessId,
                        window.Title,
                        x,
                        y,
                        tileWidth,
                        tileHeight,
                        $"SetWindowPos failed with Win32 error {error}."));
                    continue;
                }

                results.Add(new EmulatorWindowPlacement(
                    target.Device.Id,
                    target.Device.AvdName,
                    true,
                    "tiled",
                    window.Handle.ToInt64(),
                    window.ProcessId,
                    window.Title,
                    x,
                    y,
                    tileWidth,
                    tileHeight,
                    "The exact emulator window was restored, tiled, and placed in the topmost band."));
            }
        });

        await _audit.WriteAsync("emulator-windows-tiled", new
        {
            workArea,
            requested = targets.Length,
            succeeded = results.Count(item => item.Success),
            results
        }, cancellationToken);
        return results;
    }

    private static DeviceRuntime GetRuntime(LightDroidState state, string deviceId) =>
        state.Runtimes.TryGetValue(deviceId, out var runtime)
            ? runtime
            : new DeviceRuntime { DeviceId = deviceId, UpdatedAt = DateTimeOffset.UtcNow };

    private static IReadOnlyList<WindowInfo> EnumerateVisibleWindows()
    {
        var windows = new List<WindowInfo>();
        _ = EnumWindows((handle, parameter) =>
        {
            var length = GetWindowTextLength(handle);
            if (length <= 0)
            {
                return true;
            }

            var title = new StringBuilder(length + 1);
            _ = GetWindowText(handle, title, title.Capacity);
            var text = title.ToString().Trim();
            if (string.IsNullOrEmpty(text))
            {
                return true;
            }

            _ = parameter;
            GetWindowThreadProcessId(handle, out var processId);
            windows.Add(new WindowInfo(handle, processId, text));
            return true;
        }, nint.Zero);
        return windows;
    }

    private sealed record WindowInfo(nint Handle, uint ProcessId, string Title);

    [StructLayout(LayoutKind.Sequential)]
    private struct Rect
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    private delegate bool EnumWindowsProc(nint windowHandle, nint parameter);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool EnumWindows(EnumWindowsProc callback, nint parameter);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool IsWindowVisible(nint windowHandle);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern int GetWindowText(nint windowHandle, StringBuilder text, int maximumCount);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern int GetWindowTextLength(nint windowHandle);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint GetWindowThreadProcessId(nint windowHandle, out uint processId);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool ShowWindow(nint windowHandle, int command);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool BringWindowToTop(nint windowHandle);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetForegroundWindow(nint windowHandle);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetWindowPos(
        nint windowHandle,
        nint insertAfter,
        int x,
        int y,
        int width,
        int height,
        uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SystemParametersInfo(
        uint action,
        uint parameter,
        out Rect value,
        uint update);

    private static void ForceForeground(nint hWnd)
    {
        var foreHwnd = GetForegroundWindow();
        var foreThread = foreHwnd != nint.Zero ? GetWindowThreadProcessId(foreHwnd, out _) : 0;
        var currentThread = GetCurrentThreadId();
        if (foreThread != 0 && foreThread != currentThread)
        {
            _ = AttachThreadInput(currentThread, foreThread, true);
            _ = BringWindowToTop(hWnd);
            _ = ShowWindow(hWnd, SwRestore);
            _ = SetForegroundWindow(hWnd);
            _ = AttachThreadInput(currentThread, foreThread, false);
        }
        else
        {
            _ = BringWindowToTop(hWnd);
            _ = ShowWindow(hWnd, SwRestore);
            _ = SetForegroundWindow(hWnd);
        }
    }

    private static void ExecuteOnInteractiveDesktop(Action action)
    {
        if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            action();
            return;
        }

        Exception? error = null;
        var hDesk = OpenDesktop("Default", 0, false, 0x01FF);
        if (hDesk == nint.Zero)
        {
            hDesk = OpenDesktop("Default", 0, false, 0x10000000); // GENERIC_ALL
        }
        if (hDesk == nint.Zero)
        {
            hDesk = OpenDesktop("Default", 0, false, 0x0001 /* DESKTOP_READOBJECTS */ | 0x0080 /* DESKTOP_WRITEOBJECTS */);
        }
        var errOpen = Marshal.GetLastPInvokeError();
        var okSet = false;
        var errSet = 0;

        var thread = new Thread(() =>
        {
            try
            {
                if (hDesk != nint.Zero)
                {
                    okSet = SetThreadDesktop(hDesk);
                    errSet = Marshal.GetLastPInvokeError();
                }

                LastDesktopDiag = $"hDesk={hDesk}, errOpen={errOpen}, okSet={okSet}, errSet={errSet}";
                action();
            }
            catch (Exception exception)
            {
                error = exception;
            }
            finally
            {
                if (hDesk != nint.Zero)
                {
                    _ = CloseDesktop(hDesk);
                }
            }
        });
        thread.SetApartmentState(ApartmentState.MTA);
        thread.Start();
        thread.Join();

        if (error is not null)
        {
            throw error;
        }
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern nint OpenDesktop(string lpszDesktop, uint dwFlags, bool fInherit, uint dwDesiredAccess);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetThreadDesktop(nint hDesktop);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CloseDesktop(nint hDesktop);

    [DllImport("user32.dll")]
    private static extern nint GetForegroundWindow();

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);

    [DllImport("kernel32.dll")]
    private static extern uint GetCurrentThreadId();
}
