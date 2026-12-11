# Moves an engine checkout that Setup made from X2Win's recipe onto the current recipe
# (engine-patches\<recipe>: darner by default, cnf-x2win for X2Win CNF), after an update
# changed it. Used by setup.ps1 and update.ps1.
# A checkout with its own commits or edits is somebody's work: it is left as it is.
#
#   powershell -ExecutionPolicy Bypass -File scripts\upgrade-engine.ps1 -EngineRoot engines\darner
#   powershell -ExecutionPolicy Bypass -File scripts\upgrade-engine.ps1 -EngineRoot engines\cnf -Recipe cnf-x2win
#
# Exit code: 0 the checkout is on the current recipe (ready to build),
#            2 kept as it is (its own changes), 1 the move failed (the earlier version is back).
[CmdletBinding()]
param([Parameter(Mandatory)][string]$EngineRoot, [string]$Recipe = 'darner')
$ErrorActionPreference = 'Continue'
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
if ($Recipe -notmatch '^[a-z0-9-]+$') { throw 'Invalid recipe name.' }
$manifest = Join-Path $PSScriptRoot "..\engine-patches\$Recipe\manifest.json"
# (Not $recipe: PowerShell names ignore case, so it would be the [string] -Recipe parameter.)
$plan = Get-Content $manifest -Raw | ConvertFrom-Json
# Darner's manifest predates these fields; newer recipes carry their name, hosts and safety copy.
$name = if ($plan.name) { $plan.name } else { 'Darner' }
$sources = if ($plan.sources) { @($plan.sources) } else { @('https://git.gtahub.st/TrustNo1/Darner.git', 'https://github.com/tyr0nsur/Darner.git', 'https://codefloe.com/TrustNo1/Darner') }
$bundle = if ($plan.bundle) { $plan.bundle } else { 'darner' }
$engine = (Resolve-Path -LiteralPath $EngineRoot).ProviderPath

if ((git -C $engine rev-parse 'HEAD^{tree}') -eq $plan.result_tree) { exit 0 }
$subject = git -C $engine log -1 --format=%s
$clean = @(git -C $engine status --porcelain).Count -eq 0
if (-not $clean -or $subject -ne "Apply the verified X2Win source recipe (provenance: engine-patches/$Recipe)") {
    Write-Host "$name here has its own changes: kept as it is."
    exit 2
}
$before = git -C $engine rev-parse HEAD
git -C $engine cat-file -e "$($plan.base_commit)^{commit}" 2>$null
if ($LASTEXITCODE -ne 0) {
    # The same places Setup downloads from (scripts\setup.ps1).
    foreach ($src in $sources) {
        git @noLogin -C $engine fetch --quiet $src $plan.base_commit
        if ($LASTEXITCODE -eq 0) { break }
    }
    # Every host gone: this PC's safety copy (scripts\save-sources.ps1).
    $saved = Join-Path $env:LOCALAPPDATA "x2win\sources\$bundle.bundle"
    git -C $engine cat-file -e "$($plan.base_commit)^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0 -and (Test-Path -LiteralPath $saved)) {
        git -C $engine fetch --quiet $saved 'refs/*:refs/x2win-saved/*'
    }
}
git -C $engine checkout --quiet --detach $plan.base_commit
if ($LASTEXITCODE -eq 0) {
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'apply-engine-fixes.ps1') -EngineRoot $engine -Manifest $manifest
    if ($LASTEXITCODE -eq 0) { Write-Host "$name is on the current X2Win recipe."; exit 0 }
}
git -C $engine checkout --quiet --force --detach $before
Write-Host "Could not move $name to the new recipe: it keeps its earlier version."
exit 1
