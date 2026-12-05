# Policy and native-query checks only; no game, memory pressure or disk filling.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\bench-memory.ps1')
$checks = 0
function Check($condition, $message) {
    if (-not $condition) { throw $message }
    $script:checks++
    Write-Host "PASS: $message"
}
$base = @{ Mode='strict'; FreeRamGB=8.0; StrictFloorGB=6.0; FreeCommitGB=20.0; FreeDiskGB=20.0; WindowsLow=$false }
Check ($null -eq (Get-BenchMemoryStop @base)) 'Healthy strict run is allowed'
$base.FreeRamGB=5.9
Check ((Get-BenchMemoryStop @base) -like 'RAM guard:*') 'Strict mode retains the original requested floor'
$base.StrictFloorGB=0
Check ((Get-BenchMemoryStop @base) -like '*invalid strict*') 'An invalid strict floor cannot silently disable its reserve'
$base.StrictFloorGB=6
$base.Mode='system'; $base.FreeRamGB=2.3
Check ($null -eq (Get-BenchMemoryStop @base)) 'System mode distinguishes a budget cutoff from pressure'
$base.FreeRamGB=0.99
Check ((Get-BenchMemoryStop @base) -like 'RAM guard:*') 'System mode never removes the 1 GB hard reserve'
$base.FreeRamGB=8; $base.WindowsLow=$true
Check ((Get-BenchMemoryStop @base) -like '*Windows signalled*') 'Windows low memory stops either mode regardless of free-RAM number'
$base.WindowsLow=$false; $base.FreeCommitGB=3.9
Check ((Get-BenchMemoryStop @base) -like 'commit guard:*') 'Commit exhaustion is guarded separately from RAM'
$base.FreeCommitGB=20; $base.FreeDiskGB=3.9
Check ((Get-BenchMemoryStop @base) -like 'disk guard:*') 'Disk reserve cannot be bypassed by healthy memory'
$base.FreeDiskGB=20; $base.WindowsLow=$null
Check ((Get-BenchMemoryStop @base) -like '*unavailable*') 'Missing Windows signal fails closed'
$base.WindowsLow=$false; $base.FreeRamGB=[double]::NaN
Check ((Get-BenchMemoryStop @base) -like '*invalid*') 'NaN cannot turn off the guard'
$base.FreeRamGB=8; $base.FreeCommitGB=[double]::PositiveInfinity
Check ((Get-BenchMemoryStop @base) -like '*invalid*') 'Invalid commit telemetry fails closed'
$base.FreeCommitGB=20; $base.FreeDiskGB=-1
Check ((Get-BenchMemoryStop @base) -like '*invalid*') 'Invalid disk telemetry fails closed'
$base.FreeRamGB=1; $base.FreeCommitGB=4; $base.FreeDiskGB=4
Check ($null -eq (Get-BenchMemoryStop @base)) 'Exact documented system reserves are accepted'
$probe = New-BenchMemoryProbe
try {
    $read = $probe.Read()
    Check ($read.AvailablePhysical -ge 0 -and $read.AvailableCommit -ge 0 -and $read.WindowsLow -is [bool]) 'Windows supplies native totals and a real boolean warning'
} finally { $probe.Dispose() }
$probe.Dispose()
$closedRefused=$false
try { $null=$probe.Read() } catch { $closedRefused=$true }
Check $closedRefused 'Disposed probes cannot return a false healthy reading'
$disk = Get-BenchDiskFreeGB @([IO.DriveInfo]::new([IO.Path]::GetPathRoot($PSScriptRoot)))
Check ($disk -ge 0 -and -not [double]::IsInfinity($disk)) 'Local drive free space can be read without writing files'
$emptyRefused=$false
try { $null=Get-BenchDiskFreeGB @() } catch { $emptyRefused=$true }
Check $emptyRefused 'An unavailable drive inventory fails closed'
Write-Host "$checks resource-guard checks passed"
