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
        return [pscustomobject]@{ at = $at; stage = $marker.stage; evidence = $evidence }
    } catch { return $null } # An atomic writer may not have published its record yet.
}
