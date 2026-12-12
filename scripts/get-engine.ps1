# Downloads an engine's source for a recipe (engine-patches\<recipe>\manifest.json) into its folder:
# a clone from the recipe's first host that has its pinned base commit (else this PC's safety copy,
# scripts\save-sources.ps1, else X2Win's own mirror of it on GitHub), checked out at that commit, our verified patches applied
# (apply-engine-fixes.ps1; a recipe without patches is the upstream source as it is), the source
# tree checked against the recipe's, and the recipe's extra source put beside it
# (engine-extra.ps1: Vodka RDNA's replacement shaders). Nothing is built here.
# Used by setup.ps1 (after it asks) and update.ps1 (an AMD PC's main engine, when it is missing).
#
#   powershell -ExecutionPolicy Bypass -File scripts\get-engine.ps1 -Recipe vodka-rdna -EngineRoot engines\vodka-rdna
#
# Exit code: 0 the source is in place, 1 it could not be had (nothing is left behind), 2 the
# folder is there already (kept as it is).
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Recipe, [Parameter(Mandatory)][string]$EngineRoot)
$ErrorActionPreference = 'Continue'
if ($Recipe -notmatch '^[a-z0-9-]+$') { throw 'Invalid recipe name.' }
# A deleted repository asks for a sign-in instead of saying it is gone: never ask, just fail and try the next.
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
$manifest = (Resolve-Path (Join-Path $PSScriptRoot "..\engine-patches\$Recipe\manifest.json")).ProviderPath
$plan = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
$dest = [IO.Path]::GetFullPath($EngineRoot)
if (Test-Path -LiteralPath $dest) { Write-Host "$dest is there already: kept as it is."; exit 2 }
$parent = Split-Path -Parent $dest
New-Item -ItemType Directory -Force -Path $parent | Out-Null
$sources = @($plan.sources)
$saved = Join-Path $env:LOCALAPPDATA "x2win\sources\$($plan.bundle).bundle"
if (Test-Path -LiteralPath $saved) { $sources += $saved }
# Last: X2Win's own mirror of the pinned commit (scripts\push-engine-mirrors.ps1), for when every
# upstream link is gone. Only that commit's history is fetched; the tree is still checked below.
$mirror = 'https://github.com/X2Win-scarlett/X2Win'
$sources += "mirror:$mirror"

foreach ($src in $sources) {
    $pending = Join-Path $parent ('.' + $Recipe + '-fetch-' + [guid]::NewGuid().ToString('N'))
    try {
        if ($src -like 'mirror:*') {
            git init --quiet $pending
            git @noLogin -C $pending fetch --quiet --no-tags $src.Substring(7) "refs/mirror/$($plan.bundle)/$($plan.base_commit):refs/heads/x2win-pinned"
            if ($LASTEXITCODE -ne 0) { throw 'not in the mirror' }
        } else {
            git @noLogin clone --quiet --no-checkout -- $src $pending
            if ($LASTEXITCODE -ne 0) { throw 'clone failed' }
        }
        git -C $pending cat-file -e "$($plan.base_commit)^{commit}" 2>$null
        if ($LASTEXITCODE -ne 0) {
            git @noLogin -C $pending fetch --quiet origin $plan.base_commit
            if ($LASTEXITCODE -ne 0) { throw 'the pinned commit is not there' }
        }
        git -C $pending checkout --quiet --detach $plan.base_commit
        if ($LASTEXITCODE -ne 0 -or (git -C $pending rev-parse HEAD) -ne $plan.base_commit) { throw 'the pinned source could not be checked out' }
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'apply-engine-fixes.ps1') -EngineRoot $pending -Manifest $manifest
        if ($LASTEXITCODE -ne 0) { throw 'our patches did not apply' }
        if ((git -C $pending rev-parse 'HEAD^{tree}') -ne $plan.result_tree) { throw 'the source differs from the verified recipe' }
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'engine-extra.ps1') -EngineRoot $pending -Recipe $Recipe
        if ($LASTEXITCODE -ne 0) { throw "the recipe's extra source could not be had" }
        if (Test-Path -LiteralPath $dest) { throw 'the folder appeared during the download' }
        Move-Item -LiteralPath $pending -Destination $dest
        Write-Host "$($plan.name)'s source is in $dest (verified tree $($plan.result_tree.Substring(0, 10)))."
        exit 0
    } catch {
        Write-Host "Could not get $($plan.name) from $($src -replace '^mirror:', 'X2Win''s mirror '): $_; trying the next place."
    } finally {
        # Delete only the staging folder this attempt made.
        if (Test-Path -LiteralPath $pending) {
            $resolved = (Resolve-Path -LiteralPath $pending).ProviderPath
            if ([IO.Path]::GetDirectoryName($resolved) -ne $parent -or [IO.Path]::GetFileName($resolved) -notlike ".$Recipe-fetch-*") {
                throw "Refusing to delete outside the staging folder: $resolved"
            }
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
Write-Host "Could not download $($plan.name) anywhere."
exit 1
