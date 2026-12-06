$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\scripts\bench-native.ps1')
$nonce='x2win-wanted-0123456789abcdef0123456789abcdef'
function Check([string]$Name, [string]$Text, [string]$Status, [bool]$Verified) {
    $r=Get-BenchWantedReceipt -Text $Text -Nonce $nonce -Level 2
    if ($r.status -ne $Status -or $r.verified -ne $Verified) { throw "$Name failed" }
}
$answer="[time] > GET_PLAYER_WANTED_LEVEL me`r`n[time] `$3 = 2`r`n"
$begin="[time] > # $nonce`r`n"
$end="[time] > # end-$nonce`r`n"
Check 'old result cannot qualify' $answer 'pending' $false
Check 'unfinished command cannot qualify' ($begin+$answer) 'pending' $false
Check 'verified current result' ($begin+$answer+$end) 'complete' $true
Check 'wrong level cannot qualify' ($begin+$answer.Replace('= 2','= 1')+$end) 'complete' $false
Check 'fault stops even without end marker' ($begin+'native faulted (0xC0000005)') 'fault' $false
Check 'missing result cannot qualify' ($begin+$end) 'invalid' $false
Check 'old fault does not poison current command' ('old faulted'+$begin+$answer+$end) 'complete' $true
Check 'forged number cannot qualify' ($begin+$answer.Replace('= 2','= 22')+$end) 'invalid' $false
$temp=Join-Path ([IO.Path]::GetTempPath()) ('x2win-native-owner-' + [guid]::NewGuid().ToString('N'))
$run=Join-Path $temp 'run'
$profile=Join-Path $temp 'profile'
$mods=Join-Path $profile 'mods'
New-Item -ItemType Directory -Path $run,$mods -Force | Out-Null
try {
    $own=Get-CimInstance Win32_Process -Filter "ProcessId=$PID"
    @{isolated=$true;mod_path=$mods;native_pid=$PID;creation_time=$own.CreationDate.ToString('o')} |
        ConvertTo-Json | Set-Content (Join-Path $run 'native-session.json')
    $refused=$false
    try { Invoke-BenchWantedLevel -Run $run -ModHome $profile -TimeoutSeconds 2 | Out-Null }
    catch { $refused=$_.Exception.Message -eq 'Owned game ended or changed' }
    if (-not $refused -or (Test-Path (Join-Path $mods 'ViceConsole.run'))) { throw 'Non-game process ownership check failed' }
} finally {
    Remove-Item -LiteralPath (Join-Path $run 'native-session.json') -ErrorAction SilentlyContinue
    foreach($directory in @($mods,$profile,$run,$temp)){Remove-Item -LiteralPath $directory -ErrorAction SilentlyContinue}
}
Write-Output '9 native receipt and ownership checks passed; live integration is a separate test.'
