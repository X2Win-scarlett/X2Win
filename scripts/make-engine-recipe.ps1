# Writes an engine recipe for Setup and the updater: our commits on top of an upstream commit,
# as mail patches in engine-patches\<recipe>, plus manifest.json naming the base commit, every
# patch's SHA-256 and the exact source tree they must produce (apply-engine-fixes.ps1 checks all
# three before it changes a file). Run it after committing engine changes, then commit the folder.
#
#   powershell -ExecutionPolicy Bypass -File scripts\make-engine-recipe.ps1 `
#       -EngineRoot engines\cnf-larpcity -Recipe cnf-x2win -Name 'X2Win CNF' `
#       -Sources https://git.larpcity.xyz/larpcity/larp -Bundle larp
#
# The base is the recipe's current base_commit unless -Base names another. Only the patch files
# (named 0001-..., with the extension the recipe already uses: Darner's are .txt) and
# manifest.json in the folder are replaced; its README and anything else stay.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$EngineRoot,
    [Parameter(Mandatory)][string]$Recipe,
    [string]$Base,
    [string]$Name,
    [string[]]$Sources,
    [string]$Bundle
)
$ErrorActionPreference = 'Stop'
if ($Recipe -notmatch '^[a-z0-9-]+$') { throw 'Invalid recipe name.' }
$engine = (Resolve-Path -LiteralPath $EngineRoot).ProviderPath
$folder = Join-Path (Resolve-Path (Join-Path $PSScriptRoot '..')).Path "engine-patches\$Recipe"
$manifestPath = Join-Path $folder 'manifest.json'
$old = if (Test-Path -LiteralPath $manifestPath) { Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json }
if (-not $Base) { $Base = $old.base_commit }
if (-not $Base) { throw 'No base commit: give -Base the first time.' }
if (-not $Name) { $Name = $old.name }
if (-not $Sources) { $Sources = @($old.sources) }
if (-not $Bundle) { $Bundle = $old.bundle }
if (-not $Name -or -not $Sources -or -not $Bundle) { throw 'The first recipe needs -Name, -Sources and -Bundle.' }
# The extension the recipe's patches already have (Darner's are .txt), .patch for a new one.
$ext = '.patch'
if ($old.patches) { $e = [IO.Path]::GetExtension(@($old.patches)[0].file); if ($e) { $ext = $e } }

if (@(git -C $engine status --porcelain --untracked-files=no).Count) { throw 'The engine checkout has uncommitted changes: commit them first.' }
$Base = git -C $engine rev-parse --verify "$Base^{commit}"
if ($LASTEXITCODE -ne 0) { throw 'The base commit is not in this checkout.' }
git -C $engine merge-base --is-ancestor $Base HEAD
if ($LASTEXITCODE -ne 0) { throw 'HEAD is not built on the base commit.' }
if (@(git -C $engine rev-list --merges "$Base..HEAD").Count) { throw 'Merges on top of the base cannot become patches: rebase first.' }

New-Item -ItemType Directory -Force -Path $folder | Out-Null
$staging = Join-Path $folder ".new-$PID"
if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
try {
    # Reproducible patches: no signature line, full blob hashes (the short ones grow with the
    # repository), binary diffs kept.
    git -C $engine format-patch --quiet --no-numbered --no-signature --full-index --binary -o $staging "$Base..HEAD"
    if ($LASTEXITCODE -ne 0) { throw 'git format-patch failed.' }
    $files = @(Get-ChildItem -LiteralPath $staging -Filter '*.patch' | Sort-Object Name)
    if (-not $files.Count) { throw 'No commits on top of the base.' }

    # Prove the set reproduces HEAD's tree before replacing anything.
    # Beside the engine (same drive): a full source checkout is too big for a nearly full C:.
    $check = Join-Path (Split-Path -Parent $engine) ".recipe-check-$PID"
    git -C $engine worktree add --quiet --detach $check $Base
    if ($LASTEXITCODE -ne 0) { throw 'Could not make a check-out of the base.' }
    try {
        foreach ($f in $files) {
            git -C $check apply --index --whitespace=nowarn -- $f.FullName
            if ($LASTEXITCODE -ne 0) { throw "Patch $($f.Name) does not apply on the base." }
        }
        $tree = git -C $check write-tree
    } finally {
        git -C $engine worktree remove --force $check
    }
    $headTree = git -C $engine rev-parse 'HEAD^{tree}'
    if ($tree -ne $headTree) { throw "The patches make tree $tree, not HEAD's $headTree." }

    # The old set goes: the files its manifest names, and any numbered patch file left over.
    foreach ($p in @($old.patches)) {
        if ($p.file -and [IO.Path]::GetFileName($p.file) -eq $p.file) { Remove-Item -LiteralPath (Join-Path $folder $p.file) -ErrorAction SilentlyContinue }
    }
    Get-ChildItem -LiteralPath $folder -File | Where-Object { $_.Name -match '^\d{4}-' -and $_.Extension -in '.patch', $ext } | Remove-Item -Force
    # Not $name: PowerShell names ignore case, so that would be the -Name parameter.
    $names = foreach ($f in $files) {
        $patchFile = [IO.Path]::ChangeExtension($f.Name, $ext.TrimStart('.'))
        Move-Item -LiteralPath $f.FullName -Destination (Join-Path $folder $patchFile)
        $patchFile
    }
    $manifest = [ordered]@{
        name          = $Name
        sources       = @($Sources)
        bundle        = $Bundle
        base_commit   = $Base
        result_tree   = $headTree
        source_commit = (git -C $engine rev-parse HEAD)
        patches       = @(foreach ($patchFile in $names) {
            [ordered]@{ file = $patchFile; sha256 = (Get-FileHash -LiteralPath (Join-Path $folder $patchFile) -Algorithm SHA256).Hash.ToLower() }
        })
    }
    # UTF-8 without a byte-order mark, LF endings: the same bytes on every PC.
    $json = ($manifest | ConvertTo-Json -Depth 5) -replace "`r`n", "`n"
    [IO.File]::WriteAllText($manifestPath, $json + "`n", [Text.UTF8Encoding]::new($false))
    Write-Host "engine-patches\$Recipe`: $($files.Count) patches on $($Base.Substring(0, 10)), tree $($headTree.Substring(0, 10))"
} finally {
    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
}
