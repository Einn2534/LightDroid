using System.Runtime.InteropServices;

namespace LightDroid;

public interface IHostStorageProbe
{
    ulong? GetAvailableBytes(string path);
}

public sealed class WindowsHostStorageProbe : IHostStorageProbe
{
    public ulong? GetAvailableBytes(string path)
    {
        // Query the nearest existing parent on the actual target volume, including
        // mounted folders. AvailableToCaller also respects the caller's quota.
        var directory = Path.GetFullPath(path);
        while (!Directory.Exists(directory))
        {
            directory = Path.GetDirectoryName(directory);
            if (directory is null) return null;
        }

        return GetDiskFreeSpaceEx(directory, out var available, out _, out _) ? available : null;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetDiskFreeSpaceEx(string directory, out ulong availableToCaller,
        out ulong totalBytes, out ulong totalFreeBytes);
}

public sealed record StorageAdmissionDecision(bool Allowed, ulong? AvailableBytes, ulong RequiredBytes, string Reason);

public sealed class StorageAdmission(IHostStorageProbe storage)
{
    public const ulong MinimumFreeBytes = 10UL * 1024 * 1024 * 1024;

    public StorageAdmissionDecision Evaluate(string path)
    {
        var available = storage.GetAvailableBytes(path);
        var reason = available is null ? "storage-metrics-unavailable"
            : available < MinimumFreeBytes ? "insufficient-storage" : "sufficient-storage";
        return new StorageAdmissionDecision(reason == "sufficient-storage", available, MinimumFreeBytes, reason);
    }
}
