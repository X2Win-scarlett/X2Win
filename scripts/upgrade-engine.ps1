# Moves a Darner checkout that Setup made from X2Win's recipe onto the current recipe
# (engine-patches\darner), after an update changed it. Used by setup.ps1 and update.ps1.
# A checkout with its own commits or edits is somebody's work: it is left as it is.
#
#   powershell -ExecutionPolicy Bypass -File scripts\upgrade-engine.ps1 -EngineRoot engines\darner
#
# Exit code: 0 the checkout is on the current recipe (ready to build),
#            2 kept as it is (its own changes), 1 the move failed (the earlier version is back).
[CmdletBinding()]
param([Parameter(Mandatory)][string]$EngineRoot)
$ErrorActionPreference = 'Continue'
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
$recipe = Get-Content (Join-Path $PSScriptRoot '..\engine-patches\darner\manifest.json') -Raw | ConvertFrom-Json
$engine = (Resolve-Path -LiteralPath $EngineRoot).ProviderPath

if ((git -C $engine rev-parse 'HEAD^{tree}') -eq $recipe.result_tree) { exit 0 }
$subject = git -C $engine log -1 --format=%s
$clean = @(git -C $engine status --porcelain).Count -eq 0
if (-not $clean -or $subject -ne 'Apply the verified X2Win source recipe (provenance: engine-patches/darner)') {
    Write-Host 'Darner here has its own changes: kept as it is.'
    exit 2
}
$before = git -C $engine rev-parse HEAD
git -C $engine cat-file -e "$($recipe.base_commit)^{commit}" 2>$null
if ($LASTEXITCODE -ne 0) {
    # The same places Setup downloads from (scripts\setup.ps1).
    foreach ($src in 'https://git.gtahub.st/TrustNo1/Darner.git', 'https://github.com/tyr0nsur/Darner.git', 'https://codefloe.com/TrustNo1/Darner') {
        git @noLogin -C $engine fetch --quiet $src $recipe.base_commit
        if ($LASTEXITCODE -eq 0) { break }
    }
    # Every host gone: this PC's safety copy (scripts\save-sources.ps1).
    $saved = Join-Path $env:LOCALAPPDATA 'x2win\sources\darner.bundle'
    git -C $engine cat-file -e "$($recipe.base_commit)^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0 -and (Test-Path -LiteralPath $saved)) {
        git -C $engine fetch --quiet $saved 'refs/*:refs/x2win-saved/*'
    }
}
git -C $engine checkout --quiet --detach $recipe.base_commit
if ($LASTEXITCODE -eq 0) {
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'apply-engine-fixes.ps1') -EngineRoot $engine
    if ($LASTEXITCODE -eq 0) { Write-Host 'Darner is on the current X2Win recipe.'; exit 0 }
}
git -C $engine checkout --quiet --force --detach $before
Write-Host 'Could not move Darner to the new recipe: it keeps its earlier version.'
exit 1
