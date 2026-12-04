# Repeatable, isolated Darner performance/visual gauntlet for the user's own game files.
# It never edits the source save or reuses a running game process. -Loop repeats rounds,
# stopping on a crash, a stalled startup, device loss, or a machine safety threshold.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$GameExe,
    [string]$SourceDataDir = (Join-Path $env:LOCALAPPDATA 'x2win\data'),
    [string]$CacheDir = (Join-Path $env:LOCALAPPDATA 'x2win\cache'),
    [string]$OutputRoot = (Join-Path $env:LOCALAPPDATA 'x2win\gauntlet'),
    [ValidateRange(30, 1800)][int]$SampleSeconds = 120,
    [ValidateRange(30, 1800)][int]$WorldTimeoutSeconds = 900,
    [ValidateRange(15, 600)][int]$InputTimeoutSeconds = 300,
    [ValidateRange(0, 300)][int]$WarmupSeconds = 20,
    [ValidateRange(1, 32)][int]$PreloadJobs = 4,
    [ValidateRange(1, 100)][int]$Rounds = 1,
    [ValidateRange(5, 12)][double]$MinFreeRamGB = 6,
    [ValidateRange(8, 32)][double]$StartFreeRamGB = 14.5,
    [ValidateRange(60, 95)][int]$MaxGpuTempC = 88,
    [switch]$Loop,
    [switch]$SkipPreload,
    [switch]$CaptureVisuals
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$playScript = Join-Path $PSScriptRoot 'play-nvidia.ps1'
$releaseExe = Join-Path $repo 'target\release\darner.exe'
$diagExe = Join-Path $repo 'target\diag\darner.exe'
$gameExePath = (Resolve-Path -LiteralPath $GameExe).ProviderPath
$sourceDataPath = (Resolve-Path -LiteralPath $SourceDataDir).ProviderPath
$cachePath = [IO.Path]::GetFullPath($CacheDir)
$outputPath = [IO.Path]::GetFullPath($OutputRoot)
$gameDir = Split-Path -Parent $gameExePath
$roundsRoot = Join-Path $outputPath 'rounds'
$summaryCsv = Join-Path $outputPath 'results.csv'

if (-not (Test-Path -LiteralPath $releaseExe)) { throw "Release Darner is missing: $releaseExe" }
if (-not (Test-Path -LiteralPath $playScript)) { throw "The NVIDIA play script is missing: $playScript" }
if (-not (Test-Path -LiteralPath $sourceDataPath)) { throw "Save source is missing; refusing to run against the user's live saves: $sourceDataPath" }
if (-not (Test-Path -LiteralPath $cachePath)) { throw "Shared shader cache is missing: $cachePath" }
if (-not (Test-Path -LiteralPath (Join-Path $gameDir 'shaders.rpf')) -and
    -not (Test-Path -LiteralPath (Join-Path $gameDir 'MicrosoftGame.config'))) {
    throw "The game folder does not look complete: $gameDir"
}

New-Item -ItemType Directory -Force -Path $roundsRoot | Out-Null

function Get-OwnedGameProcesses {
    @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match '^(darner|game_scarlett_master|victory)$'
    })
}

function Assert-NoGameAlreadyRunning {
    $running = Get-OwnedGameProcesses
    if ($running.Count -gt 0) {
        $list = ($running | ForEach-Object { "$($_.ProcessName) pid=$($_.Id)" }) -join ', '
        throw "A game/runtime process is already running ($list). Leaving it untouched."
    }
}

function Get-FreeRamGB {
    $os = Get-CimInstance Win32_OperatingSystem
    return [double]$os.FreePhysicalMemory / 1048576
}

function Get-GpuTemperatureC {
    $smi = Get-Command 'nvidia-smi.exe' -ErrorAction SilentlyContinue
    if (-not $smi) { $smi = Get-Command 'nvidia-smi' -ErrorAction SilentlyContinue }
    if (-not $smi) { return $null }
    $raw = & $smi.Source --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>$null | Select-Object -First 1
    $parsed = 0
    if ([int]::TryParse(("$raw").Trim(), [ref]$parsed)) { return $parsed }
    return $null
}

function Stop-OwnedTree([int]$RootPid) {
    if (Get-Process -Id $RootPid -ErrorAction SilentlyContinue) {
        & taskkill.exe /PID $RootPid /T /F 2>$null | Out-Null
    }
}

function Quote-Arg([string]$Value) {
    '"' + $Value.Replace('"', '\"') + '"'
}

function Start-LoggedProcess([string]$FilePath, [string]$Arguments, [string]$WorkingDirectory, [string]$Stdout, [string]$Stderr) {
    # Windows PowerShell 5.1 can lose the exit code for Darner's long-running preload
    # process when Start-Process owns redirected handles. Let cmd own the redirection
    # and keep its synchronous child exit status for Wait-GuardedProcess.
    $command = '"{0}" {1} 1>"{2}" 2>"{3}"' -f $FilePath, $Arguments, $Stdout, $Stderr
    $cmdArguments = '/d /s /c "' + $command + '"'
    Start-Process -FilePath $env:ComSpec -ArgumentList $cmdArguments -WorkingDirectory $WorkingDirectory -WindowStyle Hidden -PassThru
}

function Wait-GuardedProcess($Process, [int]$TimeoutSeconds, [string]$Stage) {
    $started = Get-Date
    $lastNote = $started
    while ($true) {
        $Process.Refresh()
        if ($Process.HasExited) { break }
        if (((Get-Date) - $started).TotalSeconds -gt $TimeoutSeconds) {
            Stop-OwnedTree $Process.Id
            throw "$Stage exceeded its $TimeoutSeconds second limit; its process tree was stopped."
        }
        $free = Get-FreeRamGB
        if ($free -lt $MinFreeRamGB) {
            Stop-OwnedTree $Process.Id
            throw "$Stage stopped at $([math]::Round($free, 1)) GiB free RAM; its process tree was stopped."
        }
        $temp = Get-GpuTemperatureC
        if ($null -ne $temp -and $temp -ge $MaxGpuTempC) {
            Stop-OwnedTree $Process.Id
            throw "$Stage stopped at $temp C GPU temperature; its process tree was stopped."
        }
        if (((Get-Date) - $lastNote).TotalSeconds -ge 30) {
            Write-Host ("{0} still running; {1:N1} GiB RAM free{2}" -f $Stage, $free, $(if ($null -ne $temp) { ", GPU $temp C" } else { '' }))
            $lastNote = Get-Date
        }
        Start-Sleep -Seconds 5
    }
    $Process.WaitForExit()
    if ($Process.ExitCode -ne 0) { throw "$Stage exited with code $($Process.ExitCode)." }
}

function Add-TestKey([string]$Path, [string]$Line) {
    [IO.File]::AppendAllText($Path, $Line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
    Write-Host "Test input: $Line"
}

function Read-SharedLog([string]$Path) {
    for ($attempt = 0; $attempt -lt 12; $attempt++) {
        $stream = $null
        $reader = $null
        try {
            $stream = [IO.FileStream]::new($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
            $reader = [IO.StreamReader]::new($stream)
            return $reader.ReadToEnd()
        } catch [IO.IOException] {
            if ($attempt -eq 11) {
                Write-Warning "Could not read the run log after waiting: $Path ($($_.Exception.Message))"
                return ''
            }
            Start-Sleep -Milliseconds 250
        } finally {
            if ($null -ne $reader) { $reader.Dispose() }
            elseif ($null -ne $stream) { $stream.Dispose() }
        }
    }
    return ''
}

function Read-FrameStats([string]$Path) {
    $items = New-Object 'System.Collections.Generic.List[object]'
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    $pattern = 'INFO darner_gpu::host: (?<fps>[\d.]+) fps, (?<ms>[\d.]+) ms/frame .*?, (?<draws>\d+) draws/frame, dropped (?<drop>\d+)'
    foreach ($line in (Read-SharedLog $Path) -split "`n") {
        $plain = [regex]::Replace($line, '\x1B\[[0-?]*[ -/]*[@-~]', '')
        if ($plain -match $pattern) {
            $stamp = [regex]::Match($plain, '\d{4}-\d\d-\d\dT\S+').Value.TrimStart([char]0xFEFF)
            $items.Add([pscustomobject]@{
                Time = [DateTime]::Parse($stamp, [Globalization.CultureInfo]::InvariantCulture)
                Fps = [double]$Matches.fps
                Ms = [double]$Matches.ms
                Draws = [int]$Matches.draws
                Dropped = [int]$Matches.drop
            })
        }
    }
    return $items.ToArray()
}

function Get-Percentile([double[]]$Values, [double]$Fraction) {
    if (-not $Values -or $Values.Count -eq 0) { return 0.0 }
    $ordered = @($Values | Sort-Object)
    $index = [int][math]::Floor(($ordered.Count - 1) * $Fraction)
    return [double]$ordered[$index]
}

function Invoke-GameRun([int]$Round, [string]$Label, [bool]$FrameGenOn, [string]$Build, [int]$Duration, [bool]$Capture) {
    Assert-NoGameAlreadyRunning
    $runId = '{0:D3}-{1}-{2}' -f $Round, $Label, (Get-Date -Format 'yyyyMMdd-HHmmss')
    $runDir = Join-Path $roundsRoot $runId
    $homeDir = Join-Path $runDir 'home'
    $dataDir = Join-Path $runDir 'test-data'
    $stdoutPath = Join-Path $runDir 'game.stdout.log'
    $stderrPath = Join-Path $runDir 'game.stderr.log'
    $keysPath = Join-Path $runDir 'keys.txt'
    $frameCsvPath = Join-Path $runDir 'frames.csv'
    $framesPath = Join-Path $runDir 'frames'
    New-Item -ItemType Directory -Force -Path $runDir, $homeDir | Out-Null
    Copy-Item -LiteralPath $sourceDataPath -Destination $dataDir -Recurse -Force
    [IO.File]::WriteAllText($keysPath, '', [Text.UTF8Encoding]::new($false))
    if ($Capture) { New-Item -ItemType Directory -Force -Path $framesPath | Out-Null }

    $env:DARNER_HOME = $homeDir
    $env:DARNER_CACHE_DIR = $cachePath
    $env:DARNER_DATA_DIR = $dataDir
    $env:DARNER_KEYS_FILE = $keysPath
    $env:DARNER_PIPELINE_BOOK = '1'
    $env:DARNER_PRELOAD_JOBS = "$PreloadJobs"
    $env:DARNER_PRELOAD_SAVE_EVERY = '180'
    Remove-Item Env:DARNER_PRELOAD -ErrorAction SilentlyContinue
    Remove-Item Env:DARNER_KEYS -ErrorAction SilentlyContinue
    Remove-Item Env:DARNER_KEYS_FROM -ErrorAction SilentlyContinue
    if ($Capture) {
        $env:DARNER_CAPTURE = $framesPath
        $env:DARNER_CAPTURE_WORLD = '1'
        $env:DARNER_CAPTURE_WORLD_SECONDS = '2,8,3'
    } else {
        Remove-Item Env:DARNER_CAPTURE -ErrorAction SilentlyContinue
        Remove-Item Env:DARNER_CAPTURE_WORLD -ErrorAction SilentlyContinue
        Remove-Item Env:DARNER_CAPTURE_WORLD_SECONDS -ErrorAction SilentlyContinue
    }

    $argsText = '-NoProfile -ExecutionPolicy Bypass -File {0} -Exe {1} -Build {2} -SeriesS -Res 1080to1440 -Dlss performance -Fps 60 -NoMenu' -f (Quote-Arg $playScript), (Quote-Arg $gameExePath), $Build
    if ($FrameGenOn) { $argsText += ' -FrameGen -FrameGenX 4' }
    # -More survives play-nvidia.ps1's deliberate environment cleanup; keyboard mode is
    # required for the title to poll DARNER_KEYS_FILE on the controller-only start screen.
    # The first scripted A must not wait for the key-file reader's INFO marker:
    # that reader is initialized only when the title first polls input. Force
    # keyboard controls so the timed key uses the keyboard path; the growing
    # file remains for movement probes afterward. The frame CSV records exact present timing
    # and periodic memory samples for diagnosis.
    $runInput = 'DARNER_MNK=1,DARNER_CONTROLS=keyboard,DARNER_KEYS=0:Enter,DARNER_KEYS_FILE={0},DARNER_BENCH_CSV={1}' -f $keysPath, $frameCsvPath
    $argsText += ' -More ' + (Quote-Arg $runInput)
    Write-Host "Starting $Label ($Build, frame generation $(if ($FrameGenOn) { '4x' } else { 'off' }))."
    $proc = Start-LoggedProcess 'powershell.exe' $argsText $repo $stdoutPath $stderrPath
    $started = Get-Date
    $keysReady = $false
    $worldAt = $null
    $measureAt = $null
    $enterCount = 0
    $nextEnter = 25
    $movementSent = $false
    $safetyFailure = $null
    $durationReached = $false
    try {
        while ($true) {
            $proc.Refresh()
            if ($proc.HasExited) { break }
            $elapsed = ((Get-Date) - $started).TotalSeconds
            $free = Get-FreeRamGB
            if ($free -lt $MinFreeRamGB) {
                $safetyFailure = "free RAM fell to $([math]::Round($free, 1)) GiB"
                Stop-OwnedTree $proc.Id
                break
            }
            $temp = Get-GpuTemperatureC
            if ($null -ne $temp -and $temp -ge $MaxGpuTempC) {
                $safetyFailure = "GPU reached $temp C"
                Stop-OwnedTree $proc.Id
                break
            }
            if (Test-Path -LiteralPath $stdoutPath) {
                $tail = Get-Content -LiteralPath $stdoutPath -Tail 120 -ErrorAction SilentlyContinue
                $plainTail = @($tail | ForEach-Object { [regex]::Replace($_, '\x1B\[[0-?]*[ -/]*[@-~]', '') })
                if (-not $keysReady -and $plainTail -match 'keys are read from a file as it grows') {
                    $keysReady = $true
                    Write-Host 'In-game scripted input is ready.'
                }
                foreach ($line in $plainTail) {
                    if ($line -match 'INFO darner_gpu::host: (?<fps>[\d.]+) fps, (?<ms>[\d.]+) ms/frame .*?, (?<draws>\d+) draws/frame' -and [int]$Matches.draws -ge 500 -and $null -eq $worldAt) {
                        $worldAt = Get-Date
                        $measureAt = [DateTime]::UtcNow.AddSeconds($WarmupSeconds)
                        Write-Host ("World detected at {0}; {1}s stabilization, then {2}s measurement." -f $worldAt.ToString('HH:mm:ss'), $WarmupSeconds, $Duration)
                        if (-not $movementSent -and $keysReady) {
                            Add-TestKey $keysPath 'W 4 2'
                            Add-TestKey $keysPath 'D 2 8'
                            $movementSent = $true
                        }
                        break
                    }
                }
            }
            if (-not $keysReady -and $null -eq $worldAt -and $elapsed -ge $InputTimeoutSeconds) {
                $safetyFailure = "title never polled scripted input within $InputTimeoutSeconds seconds"
                Stop-OwnedTree $proc.Id
                break
            }
            if ($keysReady -and $null -eq $worldAt -and $enterCount -lt 3 -and $elapsed -ge $nextEnter) {
                Add-TestKey $keysPath 'Enter 0.25'
                $enterCount++
                $nextEnter += 20
            }
            if ($null -eq $worldAt -and $elapsed -ge $WorldTimeoutSeconds) {
                $safetyFailure = "world scene did not reach 500 draws within $WorldTimeoutSeconds seconds"
                Stop-OwnedTree $proc.Id
                break
            }
            if ($null -ne $measureAt -and (Get-Date) -ge $measureAt.AddSeconds($Duration)) {
                $durationReached = $true
                Stop-OwnedTree $proc.Id
                break
            }
            Start-Sleep -Seconds 5
        }
        Start-Sleep -Milliseconds 500
        $proc.Refresh()
        if (-not $proc.HasExited) { Stop-OwnedTree $proc.Id }
    } finally {
        $proc.Dispose()
    }

    $allStats = @(Read-FrameStats $stdoutPath)
    $selected = @()
    if ($null -ne $measureAt) {
        $measurementEnd = $measureAt.AddSeconds($Duration)
        $selected = @($allStats | Where-Object { $_.Time -ge $measureAt -and $_.Time -le $measurementEnd })
    }
    $allFrameCsvRows = @()
    if (Test-Path -LiteralPath $frameCsvPath) {
        $allFrameCsvRows = @(Import-Csv -LiteralPath $frameCsvPath)
    }
    $frameCsvRows = $allFrameCsvRows
    if ($null -ne $measureAt -and $allFrameCsvRows.Count -gt 0) {
        $measurementEnd = $measureAt.AddSeconds($Duration)
        $fromUs = [long](([DateTimeOffset]$measureAt).ToUniversalTime().ToUnixTimeMilliseconds()) * 1000
        $toUs = [long](([DateTimeOffset]$measurementEnd).ToUniversalTime().ToUnixTimeMilliseconds()) * 1000
        $frameCsvRows = @($allFrameCsvRows | Where-Object {
            $presentUs = 0L
            [long]::TryParse($_.unix_us, [ref]$presentUs) -and $presentUs -ge $fromUs -and $presentUs -le $toUs
        })
    }
    $fps = @($selected | ForEach-Object { [double]$_.Fps })
    $ms = @($selected | ForEach-Object { [double]$_.Ms })
    $frameMs = @($frameCsvRows | ForEach-Object { [double]$_.frame_ms })
    $presentCallMs = @($frameCsvRows | Where-Object { $_.present_call_ms } | ForEach-Object { [double]$_.present_call_ms })
    $physicalFreeMb = @($frameCsvRows | Where-Object { [double]$_.sys_avail_phys_mb -gt 0 } | ForEach-Object { [double]$_.sys_avail_phys_mb })
    $privateMb = @($frameCsvRows | Where-Object { [double]$_.proc_private_mb -gt 0 } | ForEach-Object { [double]$_.proc_private_mb })
    $vramUsedMb = @($frameCsvRows | Where-Object { [double]$_.vram_used_mb -gt 0 } | ForEach-Object { [double]$_.vram_used_mb })
    $vramBudgetMb = @($frameCsvRows | Where-Object { [double]$_.vram_budget_mb -gt 0 } | ForEach-Object { [double]$_.vram_budget_mb })
    $frameOver100 = @($frameMs | Where-Object { $_ -gt 100 }).Count
    $frameOver250 = @($frameMs | Where-Object { $_ -gt 250 }).Count
    $frameOver500 = @($frameMs | Where-Object { $_ -gt 500 }).Count
    $logText = if (Test-Path -LiteralPath $stdoutPath) { Read-SharedLog $stdoutPath } else { '' }
    $allScreenWaits = [regex]::Matches($logText, 'a pass over the screen was waited for').Count
    $sampleWaitMs = New-Object 'System.Collections.Generic.List[double]'
    if ($null -ne $measureAt -and (Test-Path -LiteralPath $stdoutPath)) {
        $measurementEnd = $measureAt.AddSeconds($Duration)
        foreach ($line in ($logText -split "`n")) {
            if ($line -match 'a pass over the screen was waited for .*?ms=(\d+)') {
                $waitValue = [double]$Matches[1]
                $stamp = [regex]::Match($line, '\d{4}-\d\d-\d\dT\S+').Value.TrimStart([char]0xFEFF)
                $waitTime = [DateTime]::Parse($stamp, [Globalization.CultureInfo]::InvariantCulture)
                if ($waitTime -ge $measureAt -and $waitTime -le $measurementEnd) { $sampleWaitMs.Add($waitValue) }
            }
        }
    }
    $screenWaits = $sampleWaitMs.Count
    $plainLogText = [regex]::Replace($logText, '\x1B\[[0-?]*[ -/]*[@-~]', '')
    $deviceError = $plainLogText -match '(?i)device instance suspended|device removed|DXGI_ERROR_DEVICE|thread .*?panicked|access violation|out of memory'
    $stats = [pscustomobject]@{
        RunId = $runId
        Round = $Round
        Mode = $Label
        Build = $Build
        FrameGeneration = if ($FrameGenOn) { '4x' } else { 'off' }
        Preloaded = -not $SkipPreload
        Samples = $selected.Count
        MedianFps = [math]::Round((Get-Percentile $fps 0.5), 2)
        P10Fps = [math]::Round((Get-Percentile $fps 0.1), 2)
        MinFps = [math]::Round((Get-Percentile $fps 0.0), 2)
        MedianFrameMs = [math]::Round((Get-Percentile $ms 0.5), 2)
        PerPresentSamples = $frameCsvRows.Count
        FrameP50Ms = [math]::Round((Get-Percentile $frameMs 0.5), 2)
        FrameP99Ms = [math]::Round((Get-Percentile $frameMs 0.99), 2)
        FrameMaxMs = if ($frameMs.Count -gt 0) { [math]::Round(($frameMs | Measure-Object -Maximum).Maximum, 2) } else { 0 }
        FramesOver100ms = $frameOver100
        FramesOver250ms = $frameOver250
        FramesOver500ms = $frameOver500
        MaxPresentCallMs = if ($presentCallMs.Count -gt 0) { [math]::Round(($presentCallMs | Measure-Object -Maximum).Maximum, 2) } else { 0 }
        MinPhysicalFreeMB = if ($physicalFreeMb.Count -gt 0) { [math]::Round(($physicalFreeMb | Measure-Object -Minimum).Minimum, 0) } else { 0 }
        MaxProcessPrivateMB = if ($privateMb.Count -gt 0) { [math]::Round(($privateMb | Measure-Object -Maximum).Maximum, 0) } else { 0 }
        MaxVramUsedMB = if ($vramUsedMb.Count -gt 0) { [math]::Round(($vramUsedMb | Measure-Object -Maximum).Maximum, 0) } else { 0 }
        MaxVramBudgetMB = if ($vramBudgetMb.Count -gt 0) { [math]::Round(($vramBudgetMb | Measure-Object -Maximum).Maximum, 0) } else { 0 }
        HostPressureSamples = @($frameCsvRows | Where-Object { $_.host_pressured -eq '1' }).Count
        UploadRefusalSamples = @($frameCsvRows | Where-Object { [double]$_.upload_refused -gt 0 }).Count
        StatsSamplesOver250ms = @($selected | Where-Object Ms -ge 250).Count
        StatsSamplesOver500ms = @($selected | Where-Object Ms -ge 500).Count
        ScreenPipelineWaits = $screenWaits
        StartupScreenPipelineWaits = $allScreenWaits
        MaxScreenWaitMs = if ($sampleWaitMs.Count -gt 0) { [math]::Round((($sampleWaitMs | Measure-Object -Maximum).Maximum), 0) } else { 0 }
        DroppedDrawsTotal = [int](($selected | Measure-Object Dropped -Sum).Sum)
        InputReady = $keysReady
        WorldReached = ($null -ne $worldAt)
        FrameCsvScope = if ($null -ne $measureAt) { 'measurement window' } else { 'whole run; world not reached' }
        SampleWindowCompleted = $durationReached
        DeviceError = [bool]$deviceError
        FrameCsv = $frameCsvPath
        VisualFrames = if (Test-Path -LiteralPath $framesPath) { @(Get-ChildItem -LiteralPath $framesPath -Filter '*.png' -File).Count } else { 0 }
        Stdout = $stdoutPath
        Stderr = $stderrPath
        CaptureDir = if ($Capture) { $framesPath } else { '' }
        Status = if ($safetyFailure) { "STOPPED: $safetyFailure" } elseif ($deviceError) { 'FAIL: device/runtime error' } elseif (-not $worldAt) { 'FAIL: world not reached' } elseif (-not $durationReached) { 'FAIL: run ended early' } elseif ($selected.Count -lt 3) { 'FAIL: too few frame samples' } elseif ($frameCsvRows.Count -lt 30) { 'FAIL: per-present trace missing' } elseif ((Get-Percentile $fps 0.5) -ge 30 -and (Get-Percentile $fps 0.1) -ge 27 -and (Get-Percentile $frameMs 0.99) -le 33.3 -and $frameOver100 -eq 0 -and @($selected | Where-Object Ms -ge 500).Count -eq 0 -and $screenWaits -eq 0) { 'PASS: stable 30 fps target' } else { 'MEASURED: below stable 30 fps target' }
    }
    $stats | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $runDir 'result.json') -Encoding UTF8
    if (Test-Path -LiteralPath $summaryCsv) {
        $stats | Export-Csv -LiteralPath $summaryCsv -NoTypeInformation -Append -Encoding UTF8
    } else {
        $stats | Export-Csv -LiteralPath $summaryCsv -NoTypeInformation -Encoding UTF8
    }
    Write-Host ("{0}: {1}; median {2:N1} fps, p10 {3:N1}, min {4:N1}; frame p99 {5:N1} ms, >100ms presents {6}, >500ms presents {7}; screen-pipeline waits {8}; visual PNGs {9}" -f $Label, $stats.Status, $stats.MedianFps, $stats.P10Fps, $stats.MinFps, $stats.FrameP99Ms, $stats.FramesOver100ms, $stats.FramesOver500ms, $screenWaits, $stats.VisualFrames)

    $dataFull = [IO.Path]::GetFullPath($dataDir)
    $outputFull = [IO.Path]::GetFullPath($outputPath).TrimEnd('\') + '\'
    if ($dataFull.StartsWith($outputFull, [StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $dataFull)) {
        Remove-Item -LiteralPath $dataFull -Recurse -Force
    }
    return $stats
}

function Invoke-Preload([int]$Round, [string]$HomeDir, [string]$DataDir) {
    if ($SkipPreload) { Write-Host 'Pipeline preload skipped by request.'; return }
    Assert-NoGameAlreadyRunning
    $preloadStamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $out = Join-Path $roundsRoot ('{0:D3}-preload-{1}.stdout.log' -f $Round, $preloadStamp)
    $err = Join-Path $roundsRoot ('{0:D3}-preload-{1}.stderr.log' -f $Round, $preloadStamp)
    $env:DARNER_HOME = $HomeDir
    $env:DARNER_CACHE_DIR = $cachePath
    $env:DARNER_DATA_DIR = $DataDir
    $env:DARNER_PRELOAD_JOBS = "$PreloadJobs"
    $env:DARNER_PIPELINE_BOOK = '1'
    $env:DARNER_PRELOAD_SAVE_EVERY = '180'
    $argsText = 'preload --jobs {0} {1}' -f $PreloadJobs, (Quote-Arg $gameDir)
    Write-Host "Preloading known shaders and pipelines on $PreloadJobs workers."
    $proc = Start-LoggedProcess $releaseExe $argsText $repo $out $err
    Wait-GuardedProcess $proc 14400 'Darner preload'
    $proc.Dispose()
    Write-Host 'Shader/pipeline preload completed.'
}

$originalDarnerEnv = @{}
foreach ($item in (Get-ChildItem Env: | Where-Object Name -like 'DARNER_*')) {
    $originalDarnerEnv[$item.Name] = $item.Value
    Remove-Item ("Env:{0}" -f $item.Name)
}

try {
    Assert-NoGameAlreadyRunning
    $freeAtStart = Get-FreeRamGB
    if ($freeAtStart -lt $StartFreeRamGB) {
        throw "Only $([math]::Round($freeAtStart, 1)) GiB RAM is free; gauntlet needs at least $StartFreeRamGB GiB to start so the game has room to load."
    }
    $drive = [IO.Path]::GetPathRoot($outputPath)
    $driveInfo = [IO.DriveInfo]::new($drive)
    if (($driveInfo.AvailableFreeSpace / 1GB) -lt 15) { throw "Less than 15 GiB free on the gauntlet output drive: $drive" }

    if ($CaptureVisuals -and -not (Test-Path -LiteralPath $diagExe)) {
        Write-Host 'Building Darner diagnostics once for real frame captures.'
        Push-Location $repo
        try { cargo build --locked --profile diag -p darner --features diagnostics }
        finally { Pop-Location }
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $diagExe)) { throw 'Diagnostics build failed.' }
    }

    $round = 0
    while ($Loop -or $round -lt $Rounds) {
        $round++
        $roundHome = Join-Path $roundsRoot ('{0:D3}-home' -f $round)
        $roundData = Join-Path $roundsRoot ('{0:D3}-preload-data' -f $round)
        New-Item -ItemType Directory -Force -Path $roundHome | Out-Null
        Copy-Item -LiteralPath $sourceDataPath -Destination $roundData -Recurse -Force
        try {
            Invoke-Preload $round $roundHome $roundData
        } finally {
            $dataFull = [IO.Path]::GetFullPath($roundData)
            $outputFull = [IO.Path]::GetFullPath($outputPath).TrimEnd('\') + '\'
            if ($dataFull.StartsWith($outputFull, [StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $dataFull)) {
                Remove-Item -LiteralPath $dataFull -Recurse -Force
            }
        }

        $run1 = Invoke-GameRun $round 'native-fps-no-framegen' $false 'release' $SampleSeconds $false
        if ($run1.Status -like 'STOPPED:*' -or $run1.DeviceError -or -not $run1.WorldReached) { throw "Gauntlet stopped after $($run1.Status)." }
        $run2 = Invoke-GameRun $round 'framegen-4x' $true 'release' $SampleSeconds $false
        if ($run2.Status -like 'STOPPED:*' -or $run2.DeviceError -or -not $run2.WorldReached) { throw "Gauntlet stopped after $($run2.Status)." }
        if ($CaptureVisuals -and $round -eq 1) {
            $visual = Invoke-GameRun $round 'visual-capture-framegen-4x' $true 'diag' 20 $true
            if ($visual.Status -like 'STOPPED:*' -or $visual.DeviceError -or -not $visual.WorldReached) { throw "Visual capture stopped after $($visual.Status)." }
        }

        Write-Host ("Round {0} complete. Results: {1}" -f $round, $summaryCsv)
        if (-not $Loop -and $round -ge $Rounds) { break }
        Write-Host 'Cooling for 30 seconds before the next measured round.'
        Start-Sleep -Seconds 30
    }
} finally {
    foreach ($item in (Get-ChildItem Env: | Where-Object Name -like 'DARNER_*')) {
        Remove-Item ("Env:{0}" -f $item.Name) -ErrorAction SilentlyContinue
    }
    foreach ($key in $originalDarnerEnv.Keys) {
        Set-Item -Path ("Env:{0}" -f $key) -Value $originalDarnerEnv[$key]
    }
}
