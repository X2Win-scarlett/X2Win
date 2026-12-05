# Resource guards for owned benchmark runs. Strict mode retains the caller's
# RAM floor. System mode is opt-in: Windows' low-memory signal plus fixed
# reserves, rather than silently treating a budget cutoff as a game crash.
function Get-BenchMemoryStop {
    param(
        [ValidateSet('strict','system')][string]$Mode,
        [double]$FreeRamGB,
        [double]$StrictFloorGB,
        [Nullable[double]]$FreeCommitGB,
        [Nullable[double]]$FreeDiskGB,
        [Nullable[bool]]$WindowsLow
    )
    if ($Mode -notin @('strict', 'system')) { return 'resource guard: no valid guard mode was selected' }
    if ($null -eq $FreeCommitGB -or $null -eq $FreeDiskGB -or $null -eq $WindowsLow) {
        return 'resource guard: a required pressure reading is unavailable'
    }
    foreach ($value in @($FreeRamGB, $FreeCommitGB, $FreeDiskGB, $StrictFloorGB)) {
        if ([double]::IsNaN($value) -or [double]::IsInfinity($value) -or $value -lt 0) {
            return 'resource guard: an invalid pressure reading was refused'
        }
    }
    if ($Mode -eq 'strict' -and $StrictFloorGB -lt 2) { return 'resource guard: invalid strict RAM floor' }
    if ($WindowsLow) { return 'resource guard: Windows signalled low physical memory' }
    if ($FreeCommitGB -lt 4) { return 'commit guard: less than 4 GB available commit' }
    if ($FreeDiskGB -lt 4) { return 'disk guard: less than 4 GB free on a required drive' }
    $floor = if ($Mode -eq 'system') { 1.0 } else { $StrictFloorGB }
    if ($FreeRamGB -lt $floor) {
        return ('RAM guard: {0:0.00} GB available (< {1:0.00} GB, {2} mode)' -f $FreeRamGB, $floor, $Mode)
    }
    return $null
}

function New-BenchMemoryProbe {
    if (-not ('DarnerBenchMemoryProbe' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public sealed class DarnerBenchMemoryProbe : IDisposable {
    [StructLayout(LayoutKind.Sequential)]
    public struct Status {
        public uint Length, Load;
        public ulong TotalPhysical, AvailablePhysical, TotalCommit, AvailableCommit;
        public ulong TotalVirtual, AvailableVirtual, AvailableExtendedVirtual;
    }
    public sealed class Reading {
        public ulong AvailablePhysical, AvailableCommit;
        public bool WindowsLow;
    }
    [DllImport("kernel32.dll", SetLastError=true)]
    private static extern IntPtr CreateMemoryResourceNotification(int kind);
    [DllImport("kernel32.dll", SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool QueryMemoryResourceNotification(IntPtr handle,
        [MarshalAs(UnmanagedType.Bool)] out bool state);
    [DllImport("kernel32.dll", SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GlobalMemoryStatusEx(ref Status status);
    [DllImport("kernel32.dll", SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CloseHandle(IntPtr handle);
    private IntPtr handle;
    public DarnerBenchMemoryProbe() {
        handle = CreateMemoryResourceNotification(0);
        if (handle == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
    }
    public Reading Read() {
        if (handle == IntPtr.Zero) throw new ObjectDisposedException("memory probe");
        bool low;
        if (!QueryMemoryResourceNotification(handle, out low))
            throw new Win32Exception(Marshal.GetLastWin32Error());
        Status status = new Status();
        status.Length = (uint)Marshal.SizeOf(typeof(Status));
        if (!GlobalMemoryStatusEx(ref status)) throw new Win32Exception(Marshal.GetLastWin32Error());
        return new Reading { AvailablePhysical = status.AvailablePhysical,
            AvailableCommit = status.AvailableCommit, WindowsLow = low };
    }
    public void Dispose() {
        IntPtr old = System.Threading.Interlocked.Exchange(ref handle, IntPtr.Zero);
        if (old != IntPtr.Zero) CloseHandle(old);
        GC.SuppressFinalize(this);
    }
    ~DarnerBenchMemoryProbe() { Dispose(); }
}
'@
    }
    New-Object DarnerBenchMemoryProbe
}

function Get-BenchDiskFreeGB([IO.DriveInfo[]]$Drives) {
    if (-not $Drives.Count) { throw 'No benchmark drives could be checked.' }
    $least = [double]::PositiveInfinity
    foreach ($drive in $Drives) {
        if (-not $drive.IsReady) { throw "Benchmark drive unavailable: $($drive.Name)" }
        $least = [math]::Min($least, $drive.AvailableFreeSpace / 1GB)
    }
    $least
}
