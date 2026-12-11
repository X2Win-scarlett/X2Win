# Reproduce X2Win's source fixes in a clean, freshly downloaded engine tree: Darner by default,
# or another recipe folder's manifest (-Manifest engine-patches\cnf-x2win\manifest.json for CNF).
# Existing installations are deliberately not reset or rewritten by Setup.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$EngineRoot,
    [string]$Manifest
)
$ErrorActionPreference = 'Stop'
if (-not $Manifest) { $Manifest = Join-Path $PSScriptRoot '..\engine-patches\darner\manifest.json' }
$manifestPath = (Resolve-Path -LiteralPath $Manifest).ProviderPath
$patchRoot = Split-Path -Parent $manifestPath
$recipe = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$engine = (Resolve-Path -LiteralPath $EngineRoot).ProviderPath.TrimEnd('\','/')
$prefix = git -C $engine rev-parse --show-prefix
if ($LASTEXITCODE -ne 0 -or $prefix -or -not (Test-Path -LiteralPath (Join-Path $engine '.git'))) {
    throw 'EngineRoot must be the root of its own Git checkout.'
}
if (@(git -C $engine status --porcelain).Count -ne 0) { throw 'Keeping this edited checkout intact; source fixes require a clean tree.' }
$tree = git -C $engine rev-parse 'HEAD^{tree}'
if ($tree -eq $recipe.result_tree) { Write-Host 'The verified X2Win source fixes are already present.'; return }
if ((git -C $engine rev-parse HEAD) -ne $recipe.base_commit) { throw 'Source base differs from the recipe; no files were changed.' }

# Verify the complete patch set before applying even its first entry.
$patches = foreach ($patch in $recipe.patches) {
    if ([IO.Path]::GetFileName($patch.file) -ne $patch.file) { throw 'Invalid patch filename.' }
    $file = Join-Path $patchRoot $patch.file
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $patch.sha256) { throw "Source patch checksum mismatch: $($patch.file)" }
    $file
}
foreach ($patch in $patches) {
    git -C $engine apply --check --index -- $patch
    if ($LASTEXITCODE -ne 0) { throw 'A source patch did not fit. The staging checkout is not ready to publish.' }
    git -C $engine apply --index --whitespace=nowarn -- $patch
    if ($LASTEXITCODE -ne 0) { throw 'Applying a source patch failed.' }
}
$tree = git -C $engine write-tree
if ($LASTEXITCODE -ne 0 -or $tree -ne $recipe.result_tree) { throw 'The resulting source differs from the verified tree.' }
# The distributable mail patches retain original authors and upstream IDs.
# This generated local commit needs no personal Git identity from an installer.
# The subject names the recipe's folder; upgrade-engine.ps1 recognises a checkout Setup made by it.
$provenance = 'engine-patches/' + (Split-Path -Leaf $patchRoot)
git -C $engine -c user.name='X2Win Build' -c user.email='build@x2win.invalid' commit --quiet -m "Apply the verified X2Win source recipe (provenance: $provenance)"
if ($LASTEXITCODE -ne 0) { throw 'Could not record the verified source fixes.' }
Write-Host "Verified X2Win engine source tree: $tree"
