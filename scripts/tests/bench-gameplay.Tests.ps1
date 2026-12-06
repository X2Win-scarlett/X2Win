# Standalone Windows PowerShell regression test; no game or Pester needed.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\bench-gameplay.ps1')
$dir = Join-Path ([IO.Path]::GetTempPath()) ('darner-marker-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir | Out-Null
$path = Join-Path $dir 'marker.json'
$before = [datetime]::UtcNow.AddSeconds(-10)
$a = Join-Path $dir 'before.png'; $b = Join-Path $dir 'after.png'
# Synthetic evidence filenames; interpretation of real screenshots belongs
# to the driver, and is never inferred from a draw count by this reader.
[IO.File]::WriteAllText($a, 'synthetic test evidence')
[IO.File]::WriteAllText($b, 'synthetic test evidence')
function Check($condition, $message) { if (-not $condition) { throw $message }; Write-Host "PASS: $message" }
function Publish($marker) { [IO.File]::WriteAllText($path, ($marker | ConvertTo-Json -Depth 3)) }
Check ($null -eq (Get-GameplayMarker $path $before)) 'No record cannot start gameplay scoring'
$marker = @{ verified=$true; at_utc=[datetime]::UtcNow.ToString('o'); stage='Synthetic boat control'; evidence=@($a,$b) }
Publish $marker
$read = Get-GameplayMarker $path $before
Check ($read.stage -eq $marker.stage) 'A valid dated two-frame record is accepted'
$marker.verified=$false; Publish $marker
Check ($null -eq (Get-GameplayMarker $path $before)) 'An unverified cutscene record is refused'
$marker.verified=$true; $marker.evidence=@($a,$a); Publish $marker
Check ($null -eq (Get-GameplayMarker $path $before)) 'One screenshot repeated cannot prove control'
$marker.evidence=@($a,(Join-Path $dir 'missing.png')); Publish $marker
Check ($null -eq (Get-GameplayMarker $path $before)) 'Missing evidence is refused'
$marker.evidence=@($a,$b); $marker.at_utc=$before.AddSeconds(-1).ToString('o'); Publish $marker
Check ($null -eq (Get-GameplayMarker $path $before)) 'A stale marker from an earlier run is refused'
$marker.at_utc=[datetime]::UtcNow.AddDays(1).ToString('o'); Publish $marker
Check ($null -eq (Get-GameplayMarker $path $before)) 'Future verification is refused'
[IO.File]::WriteAllText($path, '{')
Check ($null -eq (Get-GameplayMarker $path $before)) 'An unfinished record does not crash the run'

# Exercise the actual report window, not only the marker reader. A synthetic
# high-FPS cinematic must not contaminate the later verified gameplay rows.
$base = [datetime]::UtcNow.AddMinutes(-10)
(Get-Item -LiteralPath $a).LastWriteTimeUtc = $base.AddSeconds(1)
(Get-Item -LiteralPath $b).LastWriteTimeUtc = $base.AddSeconds(2)
$marker = @{ verified=$true; at_utc=$base.AddSeconds(10).ToString('o'); stage='Synthetic gameplay'; evidence=@($a,$b) }
Publish $marker
$rows = foreach ($second in @(0,5,10,15,20)) {
    $fps = if ($second -lt 10) { 200 } else { 20 }
    $time = $base.AddSeconds($second).ToString("yyyy-MM-ddTHH:mm:ss.fffffff'Z'")
    "$time INFO darner_gpu::host: $fps fps, 50 ms/frame (10 preparing: copies 1 ms 1 MB, textures 1 ms 1 MB; 1 on the GPU; 1 copying back 1 MB), 1000 draws/frame, dropped 0 without a host pipeline (0 being made)"
}
[IO.File]::WriteAllLines((Join-Path $dir 'darner.log'), $rows)
$summary = @{ label='synthetic'; switches=@{}; commit='test'; gpu='synthetic'; driver='test';
    exit='stopped by the script'; peak_private_gb=0; gameplay_marker=$path }
[IO.File]::WriteAllText((Join-Path $dir 'summary.json'),($summary|ConvertTo-Json -Depth 3))
$bench = Join-Path $PSScriptRoot '..\bench.ps1'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bench -From $dir -Warmup 0 -Seconds 10 | Out-Null
Check ($LASTEXITCODE -eq 0) 'The verified synthetic measurement window completes'
$scored = Get-Content (Join-Path $dir 'summary.json') -Raw | ConvertFrom-Json
Check ($scored.lines -eq 3 -and $scored.mean.fps -eq 20 -and $scored.gameplay_verified) 'Only gameplay rows are scored, excluding cinematic FPS'
[IO.File]::WriteAllText($path, '{')
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bench -From $dir -Warmup 0 -Seconds 10 | Out-Null
Check ($LASTEXITCODE -eq 1) 'An unverified run cannot report a completed gameplay window'
$scored = Get-Content (Join-Path $dir 'summary.json') -Raw | ConvertFrom-Json
Check ($scored.lines -eq 0 -and $null -eq $scored.mean.fps -and -not $scored.gameplay_verified) 'No fallback to cinematic scores when verification is missing'

# Valid controls must not turn checkpoint work or a mission-failure screen
# into a performance pass, and invalidation must retain the timer anchor.
$marker.measurement_valid=$false; Publish $marker
$read = Get-GameplayMarker $path $before.AddDays(-1)
Check ($read -and -not $read.measurement_valid -and $read.at -eq $base.AddSeconds(10)) 'Excluding scoring preserves the original control and timer anchor'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bench -From $dir -Warmup 0 -Seconds 10 | Out-Null
$scored = Get-Content (Join-Path $dir 'summary.json') -Raw | ConvertFrom-Json
Check ($LASTEXITCODE -eq 1 -and $scored.gameplay_verified -and -not $scored.measurement_valid -and $scored.lines -eq 0 -and $null -eq $scored.mean.fps) 'Checkpoint-only control evidence cannot produce FPS scores'

$marker.Remove('measurement_valid'); Publish $marker
$read = Get-GameplayMarker $path $before.AddDays(-1)
$qualification = Join-Path $dir 'measurement-qualification.json'
foreach ($record in @(
    @{measurement_valid=$false; reason='mission failed after opening menus'},
    @{measurement_valid='false'; reason='wrong type'},
    @{reason='missing validity'}
)) {
    [IO.File]::WriteAllText($qualification, ($record | ConvertTo-Json))
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bench -From $dir -Warmup 0 -Seconds 10 | Out-Null
    $scored = Get-Content (Join-Path $dir 'summary.json') -Raw | ConvertFrom-Json
    Check ($LASTEXITCODE -eq 1 -and $scored.gameplay_verified -and -not $scored.complete_window -and -not $scored.measurement_valid -and $null -eq $scored.mean.fps) ('Disqualified or malformed record has no performance pass: ' + $record.reason)
}
[IO.File]::WriteAllText($qualification, '{')
Check (-not (Get-GameplayQualification $dir $read).valid) 'Unreadable qualification fails closed'
[IO.File]::WriteAllText($qualification, '{"measurement_valid":true}')
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bench -From $dir -Warmup 0 -Seconds 10 | Out-Null
$scored = Get-Content (Join-Path $dir 'summary.json') -Raw | ConvertFrom-Json
Check ($LASTEXITCODE -eq 0 -and $scored.measurement_valid -and $scored.mean.fps -eq 20) 'Explicitly eligible valid gameplay still scores the original interval'
