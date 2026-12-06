# A manual/driver verification record, separate from the draw-count heuristic.
# Evidence must be captured before verification; merely reaching a 3D frame
# cannot prove a controllable character or a completed mission transition.
function Get-GameplayMarker([string]$Path, [datetime]$NotBefore) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        $marker = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
        if ($marker.verified -isnot [bool] -or -not $marker.verified -or -not $marker.stage) { return $null }
        $at = [DateTimeOffset]::Parse($marker.at_utc, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime
        if ($at -lt $NotBefore.ToUniversalTime() -or $at -gt [datetime]::UtcNow) { return $null }
        $evidence = @($marker.evidence)
        if (@($evidence | Sort-Object -Unique).Count -lt 2) { return $null }
        foreach ($frame in $evidence) {
            if (-not $frame -or -not (Test-Path -LiteralPath $frame -PathType Leaf)) { return $null }
            $item = Get-Item -LiteralPath $frame
            if ($item.Extension -ne '.png' -or $item.LastWriteTimeUtc -gt $at -or $item.LastWriteTimeUtc -lt $NotBefore.ToUniversalTime()) { return $null }
        }
        # Control evidence also anchors the driver's lifetime. Disqualifying a
        # measurement must not erase that anchor and abruptly stop an owned run.
        $valid = $true
        if ($marker.PSObject.Properties['measurement_valid']) {
            $valid = $marker.measurement_valid -is [bool] -and $marker.measurement_valid
        }
        return [pscustomobject]@{ at = $at; stage = $marker.stage; evidence = $evidence; measurement_valid = $valid }
    } catch { return $null } # An atomic writer may not have published its record yet.
}

# A control test may later enter menus, fail a mission, or show broken
# geometry. Preserve raw telemetry, but never score its interval as a clean
# performance test. A separate record lets the driver invalidate a completed
# run without changing control timestamps or the run's resource guards.
function Get-GameplayQualification([string]$Dir, $Marker) {
    if ($Marker -and -not $Marker.measurement_valid) {
        return [pscustomobject]@{ valid=$false; reason='control marker excludes this interval from performance scoring' }
    }
    $path = Join-Path $Dir 'measurement-qualification.json'
    if (-not (Test-Path -LiteralPath $path)) {
        return [pscustomobject]@{ valid=$true; reason=$null }
    }
    try {
        $record = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $valid = $record.measurement_valid -is [bool] -and $record.measurement_valid
        $reason = if ($record.reason) { [string]$record.reason } else { 'measurement explicitly excluded or qualification is invalid' }
        return [pscustomobject]@{ valid=$valid; reason=$reason }
    } catch {
        return [pscustomobject]@{ valid=$false; reason='measurement qualification is unreadable; no performance scores' }
    }
}
