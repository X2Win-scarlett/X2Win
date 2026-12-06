# Native commands are confined to an explicitly owned, isolated benchmark.
# A changed wanted-level value does not prove police engagement or a passing FPS test.
function Test-BenchNativeOwnerRecord {
    param($Process, [int]$NativeId, [datetime]$Started, [string]$RunPath)
    [bool]($Process -and $Process.Name -eq 'darner.exe' -and $Process.ProcessId -eq $NativeId -and
        $Process.CreationDate -eq $Started -and $Process.CommandLine -and
        $Process.CommandLine.Contains('DARNER_KEYS_FILE=' + $RunPath + '\keys.txt') -and
        $Process.CommandLine.Contains('DARNER_CAPTURE=' + $RunPath + '\frames'))
}

function Get-BenchWantedReceipt {
    param([string]$Text, [string]$Nonce, [ValidateRange(0,5)][int]$Level)
    if ($Nonce -notmatch '^x2win-wanted-[a-f0-9]{32}$') { throw 'Invalid command nonce' }
    $start = $Text.LastIndexOf('> # ' + $Nonce, [StringComparison]::Ordinal)
    if ($start -lt 0) { return [pscustomobject]@{ status='pending'; verified=$false } }
    $segment = $Text.Substring($start)
    if ($segment -match 'faulted|outside a script fiber|not in this game build|no player|the game refused') {
        return [pscustomobject]@{ status='fault'; verified=$false }
    }
    $end = $segment.IndexOf('> # end-' + $Nonce, [StringComparison]::Ordinal)
    if ($end -lt 0) { return [pscustomobject]@{ status='pending'; verified=$false } }
    $segment = $segment.Substring(0, $end)
    $match = [regex]::Match($segment, '(?m)> GET_PLAYER_WANTED_LEVEL me\r?\n[^\r\n]*\$\d+ = ([0-5])\s*\r?$')
    if (-not $match.Success) { return [pscustomobject]@{ status='invalid'; verified=$false } }
    $actual = [int]$match.Groups[1].Value
    [pscustomobject]@{ status='complete'; verified=($actual -eq $Level); wanted_level=$actual }
}

function Invoke-BenchWantedLevel {
    param(
        [Parameter(Mandatory=$true)][string]$Run,
        [Parameter(Mandatory=$true)][string]$ModHome,
        [ValidateRange(0,5)][int]$Level=2,
        [ValidateRange(2,30)][int]$TimeoutSeconds=10
    )
    $runPath = (Resolve-Path -LiteralPath $Run -ErrorAction Stop).Path.TrimEnd('\')
    $modPath = (Resolve-Path -LiteralPath (Join-Path $ModHome 'mods') -ErrorAction Stop).Path
    # The launch must have registered this private mod profile and native process.
    $session = Get-Content -LiteralPath (Join-Path $runPath 'native-session.json') -Raw -ErrorAction Stop | ConvertFrom-Json
    if ($session.mod_path -ne $modPath -or $session.isolated -ne $true) { throw 'No matching isolated mod session' }
    $nativeId = [int]$session.native_pid
    # PowerShell 7 may already decode ISO JSON dates as DateTime. Parsing its
    # display string again loses fractional seconds and rejects the same process.
    $started = [datetime]$session.creation_time
    function Confirm-BenchNativeOwner {
        $p = Get-CimInstance Win32_Process -Filter "ProcessId=$nativeId" -ErrorAction Stop
        if (-not (Test-BenchNativeOwnerRecord $p $nativeId $started $runPath)) { throw 'Owned game ended or changed' }
    }
    Confirm-BenchNativeOwner
    $nonce = 'x2win-wanted-' + [guid]::NewGuid().ToString('N')
    $lease = [IO.File]::Open((Join-Path $modPath 'x2win-command.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $command = if ($Level -eq 0) { 'CLEAR_PLAYER_WANTED_LEVEL me' } else { "VI_RAISE_PLAYER_WANTED_LEVEL me $Level" }
        $pending = Join-Path $modPath ('ViceConsole.' + $nonce + '.pending')
        @('# ' + $nonce; 'CLEAR_PLAYER_WANTED_LEVEL me'; $command; 'wait 500'; 'GET_PLAYER_WANTED_LEVEL me'; '# end-' + $nonce) |
            Set-Content -LiteralPath $pending -Encoding ASCII
        Move-Item -LiteralPath $pending -Destination (Join-Path $modPath 'ViceConsole.run') -Force
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $receipt = $null
        while ($watch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
            Confirm-BenchNativeOwner
            Start-Sleep -Milliseconds 250
            $path = Join-Path $modPath 'ViceConsole.log'
            if (-not (Test-Path -LiteralPath $path)) { continue }
            $stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
            $reader = [IO.StreamReader]::new($stream)
            try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
            $receipt = Get-BenchWantedReceipt -Text $text -Nonce $nonce -Level $Level
            if ($receipt.status -eq 'fault') {
                Confirm-BenchNativeOwner
                Stop-Process -Id $nativeId -Force
                break
            }
            if ($receipt.status -ne 'pending') { break }
        }
        $result = [ordered]@{
            nonce=$nonce; native_pid=$nativeId; expected_wanted_level=$Level
            at_utc=[DateTimeOffset]::UtcNow.ToString('o'); receipt=$receipt
            police_engagement_verified=$false; performance_qualified=$false
        }
        $result | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $runPath ($nonce + '.json')) -Encoding UTF8
        if (-not $receipt -or -not $receipt.verified) { throw 'Wanted-level verification failed; see the saved receipt' }
        [pscustomobject]$result
    } finally { $lease.Dispose() }
}
