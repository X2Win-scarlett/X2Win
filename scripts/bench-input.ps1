# Input receipt evidence only. A published/read pad is not proof of player
# movement, a completed mission, correct visuals or a passing FPS result.
function Read-BenchPadTrace([string]$Path) {
    $stream = [IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    $reader = [IO.StreamReader]::new($stream)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if (-not $line.Contains('benchmark pad reading')) { continue }
            try {
                $line = $line -replace "$([char]27)\[[0-9;]*m", ''
                $fields = @{}
                foreach ($m in [regex]::Matches($line, '\b(\w+)=(?:"([^"]*)"|(\S+))')) {
                    $fields[$m.Groups[1].Value] = if ($m.Groups[2].Success) { $m.Groups[2].Value } else { $m.Groups[3].Value }
                }
                if ($fields.phase -notin @('published', 'consumed')) { continue }
                foreach ($name in @('device','sequence','input_us','buttons','lt','rt','lx','ly','rx','ry')) {
                    if (-not $fields.ContainsKey($name)) { throw 'Incomplete pad record' }
                }
                $row = [ordered]@{
                    at = [DateTimeOffset]::Parse(($line -split '\s+', 2)[0], [Globalization.CultureInfo]::InvariantCulture)
                    phase = $fields.phase; device = [int]$fields.device
                    sequence = [uint64]$fields.sequence; input_us = [uint64]$fields.input_us; buttons = [uint32]$fields.buttons
                }
                if ($row.device -lt 0 -or $row.device -gt 4) { throw 'Not a pad device' }
                foreach ($axis in @('lt','rt','lx','ly','rx','ry')) {
                    $v = [double]::Parse($fields[$axis], [Globalization.CultureInfo]::InvariantCulture)
                    if ([double]::IsNaN($v) -or [double]::IsInfinity($v) -or [math]::Abs($v) -gt 1) { throw 'Invalid axis' }
                    if ($axis -in @('lt','rt') -and $v -lt 0) { throw 'Invalid trigger' }
                    $row[$axis] = $v
                }
                [pscustomobject]$row
            } catch { Write-Verbose $_.Exception.Message; continue } # Invalid telemetry cannot prove receipt.
        }
    } finally { $reader.Dispose() }
}

function Test-BenchPadReceiptMatch($Published, $Consumed) {
    if ($Published.phase -ne 'published' -or $Consumed.phase -ne 'consumed' -or
        $Published.device -ne $Consumed.device -or $Published.sequence -ne $Consumed.sequence -or
        $Published.input_us -ne $Consumed.input_us -or $Published.buttons -ne $Consumed.buttons -or
        $Consumed.at -lt $Published.at) { return $false }
    foreach ($axis in @('lt','rt','lx','ly','rx','ry')) {
        if ([math]::Abs($Published.$axis - $Consumed.$axis) -gt 0.000001) { return $false }
    }
    return $true
}

function Get-BenchPadReceipt {
    param(
        [object[]]$Records, [DateTimeOffset]$Start,
        [ValidateRange(0.2,60)][double]$HoldSeconds,
        [ValidateSet('lt','rt','lx','ly','rx','ry','buttons')][string]$Control,
        [double]$Value
    )
    if ([double]::IsNaN($Value) -or [double]::IsInfinity($Value) -or $Value -eq 0 -or
        ($Control -ne 'buttons' -and [math]::Abs($Value) -gt 1) -or
        ($Control -eq 'buttons' -and ($Value -lt 1 -or $Value -gt 16383 -or $Value -ne [math]::Floor($Value)))) {
        throw 'Expected input must be a nonzero axis in [-1,1] or a gamepad button mask'
    }
    $end = $Start.AddSeconds($HoldSeconds)
    $tolerance = [math]::Min(0.05, [math]::Abs($Value) / 4)
    $press = $null; $release = $null
    $published = @($Records | Where-Object phase -eq 'published' | Sort-Object at)
    $consumed = @($Records | Where-Object phase -eq 'consumed' | Sort-Object at)
    foreach ($p in $published) {
        if ($p.at -lt $Start -or $p.at -gt $end) { continue }
        $on = if ($Control -eq 'buttons') { ($p.buttons -band [uint32]$Value) -eq [uint32]$Value }
            else { [math]::Abs($p.$Control - $Value) -le $tolerance }
        if (-not $on) { continue }
        $press = $consumed | Where-Object { $_.at -le $end.AddSeconds(0.5) -and (Test-BenchPadReceiptMatch $p $_) } | Select-Object -First 1
        if ($press) { break }
    }
    if ($press) {
        foreach ($p in $published) {
            if ($p.device -ne $press.device -or $p.at -lt $end.AddSeconds(-0.1) -or $p.at -gt $end.AddSeconds(2)) { continue }
            $off = if ($Control -eq 'buttons') { ($p.buttons -band [uint32]$Value) -eq 0 }
                else { [math]::Abs($p.$Control) -le $tolerance }
            if (-not $off) { continue }
            $release = $consumed | Where-Object {
                $_.at -ge $press.at.AddSeconds($HoldSeconds - 0.2) -and $_.at -le $end.AddSeconds(2) -and (Test-BenchPadReceiptMatch $p $_)
            } | Select-Object -First 1
            if ($release) { break }
        }
    }
    [pscustomobject]@{
        control=$Control; expected=$Value; press_consumed=[bool]$press; release_consumed=[bool]$release
        press_delay_ms=if ($press) { ($press.at - $Start).TotalMilliseconds } else { $null }
        held_ms=if ($release) { ($release.at - $press.at).TotalMilliseconds } else { $null }
        visual_control_verified=$false
    }
}
