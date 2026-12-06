# Synthetic controller telemetry; no title, GPU or physical input needed.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '..\bench-input.ps1')
$dir=Join-Path ([IO.Path]::GetTempPath()) ('darner-input-test-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir|Out-Null
$path=Join-Path $dir 'trace.txt'
$start=[DateTimeOffset]::UtcNow.AddMinutes(-1)
function Check($ok,$text){if(-not $ok){throw $text};Write-Host "PASS: $text"}
function Line($seconds,$phase,$sequence,$rt,$buttons=0,$device=4){
    $at=$start.AddSeconds($seconds).ToString('o',[Globalization.CultureInfo]::InvariantCulture)
    "$at INFO darner_hle::modules::gameinput: benchmark pad reading phase=`"$phase`" device=$device sequence=$sequence input_us=$($sequence*1000) buttons=$buttons lt=0 rt=$rt lx=0 ly=0 rx=0 ry=0"
}
function Read-Lines($lines){[IO.File]::WriteAllLines($path,[string[]]$lines);@(Read-BenchPadTrace $path)}
function Receipt($records){Get-BenchPadReceipt -Records $records -Start $start -HoldSeconds 3 -Control rt -Value 1}
$good=@((Line .05 published 2 1),(Line .06 consumed 2 1),(Line 3.05 published 3 0),(Line 3.06 consumed 3 0))
$r=Read-Lines $good
$writer=[IO.File]::Open($path,'Open','Write','ReadWrite')
try { Check (@(Read-BenchPadTrace $path).Count -eq 4) 'An actively written shared log can be inspected without interrupting the game' }
finally { $writer.Dispose() }
$e=Receipt $r
if (-not ($e.press_consumed -and $e.release_consumed -and [math]::Abs($e.held_ms-3000)-lt 1)) {
    Write-Host ($e|ConvertTo-Json -Compress)
    Write-Host ('start='+$start.ToString('o')+'; rows='+$r.Count)
    $r|ForEach-Object { Write-Host ($_|ConvertTo-Json -Compress) }
}
Check ($e.press_consumed -and $e.release_consumed -and [math]::Abs($e.held_ms-3000)-lt 1) 'Matched published/read press and release prove the requested hold'
Check (-not $e.visual_control_verified) 'API receipt never certifies player movement or gameplay performance'
$e=Receipt (Read-Lines @($good[0],$good[2]))
Check (-not $e.press_consumed -and -not $e.release_consumed) 'Published states without title reads do not prove receipt'
$e=Receipt (Read-Lines @($good[0],(Line .06 consumed 9 1),$good[2],$good[3]))
Check (-not $e.press_consumed) 'A different sequence is not the commanded reading'
$e=Receipt (Read-Lines @($good[0],(Line .06 consumed 2 .5),$good[2],$good[3]))
Check (-not $e.press_consumed) 'Changed axis bytes cannot stand in for the published reading'
$e=Receipt (Read-Lines @($good[0],(Line .06 consumed 2 1 0 0),$good[2],$good[3]))
Check (-not $e.press_consumed) 'A different physical device cannot prove fallback-pad receipt'
$e=Receipt (Read-Lines @((Line -1 published 2 1),(Line -.9 consumed 2 1),$good[2],$good[3]))
Check (-not $e.press_consumed) 'A held input from before the command is excluded'
$e=Receipt (Read-Lines @($good[0],$good[1],(Line 1 published 3 0),(Line 1.01 consumed 3 0)))
Check ($e.press_consumed -and -not $e.release_consumed) 'An early release cannot prove the requested hold duration'
$e=Receipt (Read-Lines @($good[0],$good[1],$good[2]))
Check ($e.press_consumed -and -not $e.release_consumed) 'An unread neutral state does not prove release'
$e=Receipt (Read-Lines @($good[0],(Line 3.4 consumed 2 1),$good[2],$good[3]))
Check ($e.press_consumed -and -not $e.release_consumed) 'A delayed historical read cannot fabricate three seconds held'
$e=Receipt (Read-Lines @(($good[0] -replace 'input_us=2000','input_us=1999'),$good[1],$good[2],$good[3]))
Check (-not $e.press_consumed) 'The native input timestamp must also match'
$invalid=@((Line 0 published 1 NaN),(Line 0 published 1 Infinity),(Line 0 published 1 2),(Line 0 published 1 -1),
    (Line 0 published 1 0 0 5),($good[0]-replace ' sequence=2',''),($good[0]-replace 'buttons=0','buttons=4294967296'),'partial benchmark pad reading')
Check ((Read-Lines $invalid).Count -eq 0) 'Nonfinite axes, invalid triggers/devices, overflow and partial records fail closed'
$button=Read-Lines @((Line .05 published 2 0 20),(Line .06 consumed 2 0 20),(Line 3.05 published 3 0 16),(Line 3.06 consumed 3 0 16))
$e=Get-BenchPadReceipt -Records $button -Start $start -HoldSeconds 3 -Control buttons -Value 4
Check ($e.press_consumed -and $e.release_consumed) 'Button receipt respects the requested bit while other buttons remain held'
$small=Read-Lines @((Line .05 published 2 .01),(Line .06 consumed 2 .01),(Line 3.05 published 3 0),(Line 3.06 consumed 3 0))
$e=Get-BenchPadReceipt -Records $small -Start $start -HoldSeconds 3 -Control rt -Value .01
Check ($e.press_consumed -and $e.release_consumed) 'Small analog commands remain distinguishable from neutral'
$e=Get-BenchPadReceipt -Records $r -Start $start -HoldSeconds 3 -Control rt -Value .01
Check (-not $e.press_consumed) 'A full trigger does not satisfy a small analog command'
$ansi=@($good|ForEach-Object {"$([char]27)[32m$_$([char]27)[0m"})
Check ((Receipt (Read-Lines $ansi)).release_consumed) 'Terminal colors cannot hide valid receipt records'
$old=[Threading.Thread]::CurrentThread.CurrentCulture
try{
    [Threading.Thread]::CurrentThread.CurrentCulture=[Globalization.CultureInfo]::GetCultureInfo('fr-FR')
    Check ((Receipt (Read-Lines $good)).release_consumed) 'Receipt parsing is independent of decimal-comma locale'
}finally{[Threading.Thread]::CurrentThread.CurrentCulture=$old}
