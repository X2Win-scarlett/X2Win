# Puts a recipe's extra source beside an engine checkout: a folder taken whole from another
# repository at a pinned commit (the manifest's "extra": commit, path, sources, bundle).
# Vodka RDNA's repository leaves out the replacement shaders it is made for: VODKA v0.5.5's
# (skuza-oss/vodka), which its build compiles (apps\larp\build.rs) into target\shader-replace.
# Here they come from VODKA's own source at that commit, not a ready-made shader pack.
# The folder is left untracked and listed in the checkout's .git\info\exclude, so the checkout
# stays clean for apply-engine-fixes.ps1 and upgrade-engine.ps1. A recipe without "extra": nothing to do.
#
# Exit code: 0 in place (or nothing to do), 1 it could not be had.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$EngineRoot, [Parameter(Mandatory)][string]$Recipe)
$ErrorActionPreference = 'Continue'
if ($Recipe -notmatch '^[a-z0-9-]+$') { throw 'Invalid recipe name.' }
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
$plan = Get-Content (Join-Path $PSScriptRoot "..\engine-patches\$Recipe\manifest.json") -Raw | ConvertFrom-Json
$extra = $plan.extra
if (-not $extra) { exit 0 }
$engine = (Resolve-Path -LiteralPath $EngineRoot).ProviderPath
if ($extra.path -notmatch '^[A-Za-z0-9_-]+$') { throw 'Invalid extra folder name.' }
if (git -C $engine ls-tree --name-only HEAD -- $extra.path) { Write-Host "The checkout has its own $($extra.path): kept."; exit 0 }
# Put in place before at this commit: left as it is (rewriting it would make the build
# compile every shader again).
$target = Join-Path $engine $extra.path
$marker = Join-Path $engine ".git\x2win-extra-$($extra.path)"
if ((Test-Path -LiteralPath $target) -and (Test-Path -LiteralPath $marker) -and (Get-Content -LiteralPath $marker -TotalCount 1) -eq $extra.commit) { exit 0 }

git -C $engine cat-file -e "$($extra.commit)^{commit}" 2>$null
if ($LASTEXITCODE -ne 0) {
    foreach ($src in @($extra.sources)) {
        git @noLogin -C $engine fetch --quiet --no-tags $src $extra.commit
        if ($LASTEXITCODE -eq 0) { break }
    }
    $saved = Join-Path $env:LOCALAPPDATA "x2win\sources\$($extra.bundle).bundle"
    git -C $engine cat-file -e "$($extra.commit)^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0 -and (Test-Path -LiteralPath $saved)) {
        git -C $engine fetch --quiet --no-tags $saved 'refs/*:refs/x2win-extra/*'
    }
    # Then X2Win's own mirror of that commit (scripts\push-engine-mirrors.ps1).
    git -C $engine cat-file -e "$($extra.commit)^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0) {
        git @noLogin -C $engine fetch --quiet --no-tags 'https://github.com/X2Win-scarlett/X2Win' "refs/mirror/$($extra.bundle)/$($extra.commit):refs/x2win-extra/mirror"
    }
    git -C $engine cat-file -e "$($extra.commit)^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0) { Write-Host "$($extra.path) at $($extra.commit.Substring(0, 10)) could not be downloaded."; exit 1 }
}
# The folder as that commit has it (files it no longer lists go), then out of the index again.
if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
git -C $engine checkout --quiet $extra.commit -- $extra.path
$ok = $LASTEXITCODE -eq 0
git -C $engine reset --quiet -- $extra.path
if (-not $ok) { Write-Host "$($extra.path) could not be put in place."; exit 1 }
$exclude = Join-Path $engine '.git\info\exclude'
$line = "/$($extra.path)/"
if (-not ((Test-Path -LiteralPath $exclude) -and (Get-Content -LiteralPath $exclude) -contains $line)) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $exclude) | Out-Null
    Add-Content -LiteralPath $exclude -Value $line
}
Set-Content -LiteralPath $marker -Value $extra.commit -Encoding ascii
$count = @(Get-ChildItem -LiteralPath $target -Recurse -File).Count
Write-Host "$($extra.path): $count files from $($extra.commit.Substring(0, 10)) ($(@($extra.sources)[0]))."
exit 0
