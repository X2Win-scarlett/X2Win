# Keeps X2Win's engines on their newest upstream versions with X2Win's changes on top.
#
# Check only (what is new upstream for every engine X2Win builds):
#   powershell -ExecutionPolicy Bypass -File scripts\engine-updates.ps1
# Move one engine's X2Win changes onto its newest upstream version, then build, test, refresh
# its recipe (engine-patches\<recipe>) and check the recipe on a clean download:
#   powershell -ExecutionPolicy Bypass -File scripts\engine-updates.ps1 -Update vodka-x2win
# A change that no longer fits stops the move (exit 3) with the files to fix; after fixing them
# and `git rebase --continue` in the engine's folder, finish with -Update <recipe> -Resume.
#
# It never commits to X2Win or pushes: the refreshed recipe is left for review.
# Exit codes: 0 done (or nothing new), 1 failed, 3 stopped on a conflict.

param([string]$Update, [switch]$Resume, [switch]$NoBuild)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# What each engine follows upstream. Tag: the newest release tag matching the pattern; branch:
# the newest branch matching it. The version in the name orders them.
$engines = @(
    [pscustomobject]@{ Recipe = 'vodka-x2win'; Dir = 'engines\vodka-x2win'; Follow = 'tag'; Pattern = '^v(\d+\.\d+\.\d+)$'
        Build = @('build', '--locked', '--release', '-p', 'larp'); Test = @('test', '--locked', '--release', '-p', 'larp-gpu', '--lib') }
    # X2Win CNF is on LarpCity's main (its release tags are branches off it, behind main).
    [pscustomobject]@{ Recipe = 'cnf-x2win'; Dir = 'engines\cnf'; Follow = 'branch'; Pattern = '^(main)$'
        Build = @('build', '--locked', '--release', '-p', 'larp'); Test = @('test', '--locked', '--release', '-p', 'larp-gpu', '--lib') }
    [pscustomobject]@{ Recipe = 'larpcity-amd'; Dir = 'engines\larpcity-amd'; Follow = 'branch'; Pattern = '^release/amd-v(\d+\.\d+\.\d+)$'
        Build = @('build', '--locked', '--release', '-p', 'larp'); Test = @('test', '--locked', '--release', '-p', 'larp-gpu', '--lib') }
    [pscustomobject]@{ Recipe = 'vodka-rdna'; Dir = 'engines\vodka-rdna'; Follow = 'branch'; Pattern = '^(main)$'
        Build = @('build', '--locked', '--release', '-p', 'larp'); Test = @('test', '--locked', '--release', '-p', 'larp-gpu', '--lib') }
    [pscustomobject]@{ Recipe = 'darner'; Dir = 'engines\darner'; Follow = 'branch'; Pattern = '^(main)$'
        Sources = @('https://git.gtahub.st/TrustNo1/Darner.git', 'https://github.com/tyr0nsur/Darner.git', 'https://codefloe.com/TrustNo1/Darner')
        Build = @('build', '--locked', '--release', '-p', 'darner'); Test = @() }
)

function Get-Manifest($name) {
    $file = Join-Path $root "engine-patches\$name\manifest.json"
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
}

# The recipe's upstream addresses: its manifest's sources, else the table's, else the checkout's origin.
function Get-Upstreams($engine, $manifest) {
    if ($manifest -and $manifest.sources) { return @($manifest.sources) }
    if ($engine.PSObject.Properties['Sources']) { return @($engine.Sources) }
    $dir = Join-Path $root $engine.Dir
    if (Test-Path (Join-Path $dir '.git')) { return @(git -C $dir remote get-url origin) }
    return @()
}

# The first upstream address that answers, and its newest release.
function Find-Upstream($engine, $manifest) {
    foreach ($url in Get-Upstreams $engine $manifest) {
        try { $latest = Get-Latest $engine $url } catch { continue }
        if ($latest) { return [pscustomobject]@{ Url = $url; Latest = $latest } }
    }
    $null
}

# The newest upstream release: @{ Ref; Version; Commit } (tags peeled to their commit).
function Get-Latest($engine, $url) {
    $kind = if ($engine.Follow -eq 'tag') { '--tags' } else { '--heads' }
    $lines = git -c credential.helper= ls-remote $kind $url 2>$null
    if ($LASTEXITCODE -ne 0) { throw "could not reach $url" }
    $refs = @{}
    foreach ($line in $lines) {
        $sha, $ref = $line -split "`t"
        $peeled = $ref.EndsWith('^{}')
        $short = $ref -replace '^refs/(tags|heads)/', '' -replace '\^\{\}$', ''
        if ($short -notmatch $engine.Pattern) { continue }
        # A tag's own object first, its commit (^{}) wins when listed.
        if ($peeled -or -not $refs.ContainsKey($short)) { $refs[$short] = $sha }
    }
    $best = $null
    foreach ($short in $refs.Keys) {
        $null = $short -match $engine.Pattern
        $named = $Matches[1]
        $ver = if ($named -match '^\d') { [version]$named } else { [version]'0.0.0' }
        if (-not $best -or $ver -gt $best.Version) { $best = [pscustomobject]@{ Ref = $short; Version = $ver; Commit = $refs[$short] } }
    }
    $best
}

function Invoke-Cargo($dir, [string[]]$cargoArgs) {
    Push-Location $dir
    try { & cargo @cargoArgs 2>&1 | ForEach-Object { "$_" } | Select-Object -Last 4 | ForEach-Object { "    $_" } }
    finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw "cargo $($cargoArgs -join ' ') failed" }
}

if (-not $Update) {
    foreach ($engine in $engines) {
        $manifest = Get-Manifest $engine.Recipe
        $dir = Join-Path $root $engine.Dir
        $base = if ($manifest) { $manifest.base_commit } elseif (Test-Path (Join-Path $dir '.git')) { git -C $dir rev-parse HEAD } else { $null }
        $found = Find-Upstream $engine $manifest
        if (-not $found) { "{0,-14} no release matching {1} at {2}" -f $engine.Recipe, $engine.Pattern, ((Get-Upstreams $engine $manifest) -join ', '); continue }
        $url = $found.Url; $latest = $found.Latest
        $note = if ($base -eq $latest.Commit) { 'up to date' } else { 'NEW: run -Update ' + $engine.Recipe }
        if ($base -ne $latest.Commit -and $base -and (Test-Path (Join-Path $dir '.git'))) {
            git -c credential.helper= -C $dir fetch --quiet --filter=blob:limit=5m $url $latest.Commit 2>$null
            if ($LASTEXITCODE -eq 0) {
                $count = git -C $dir rev-list --count "$base..$($latest.Commit)" 2>$null
                if ($LASTEXITCODE -eq 0) { $note = "NEW: $count upstream commits since our base; run -Update $($engine.Recipe)" }
            }
        }
        $short = if ($base) { $base.Substring(0, 8) } else { '(none)' }
        "{0,-14} ours on {1}, newest {2} ({3}): {4}" -f $engine.Recipe, $short, $latest.Ref, $latest.Commit.Substring(0, 8), $note
    }
    exit 0
}

$engine = $engines | Where-Object Recipe -eq $Update
if (-not $engine) { Write-Error "No engine '$Update'. Known: $(($engines.Recipe) -join ', ')"; exit 1 }
$dir = Join-Path $root $engine.Dir
if (-not (Test-Path (Join-Path $dir '.git'))) { Write-Error "$dir is not a Git checkout (run Setup first)"; exit 1 }
$manifest = Get-Manifest $engine.Recipe
$found = Find-Upstream $engine $manifest
if (-not $found) { Write-Error "No upstream release found for $Update"; exit 1 }
$url = $found.Url; $latest = $found.Latest
$branch = "x2win-on-$($latest.Ref -replace '[^A-Za-z0-9.\-]', '-')"

try {
    if (-not $Resume) {
        if (git -C $dir status --porcelain --untracked-files=no) { throw "$dir has uncommitted changes: commit or stash them first" }
        $base = if ($manifest) { $manifest.base_commit } else { git -C $dir rev-parse HEAD }
        if ($base -eq $latest.Commit) { "$($engine.Recipe) is already on $($latest.Ref)."; exit 0 }
        "Fetching $($latest.Ref) from $url"
        git -c credential.helper= -C $dir fetch --quiet --filter=blob:limit=5m $url $latest.Commit
        if ($LASTEXITCODE -ne 0) { throw 'fetch failed' }
        $ours = [int](git -C $dir rev-list --count "$base..HEAD")
        "Moving our $ours changes from $($base.Substring(0, 8)) onto $($latest.Ref) as branch $branch (the old branch stays)"
        git -C $dir switch --quiet -c $branch
        if ($LASTEXITCODE -ne 0) { throw "could not make branch $branch (does it exist already?)" }
        git -C $dir rebase --quiet --onto $latest.Commit $base $branch 2>&1 | Select-Object -Last 3 | ForEach-Object { "    $_" }
        if ($LASTEXITCODE -ne 0) {
            $files = git -C $dir diff --name-only --diff-filter=U
            Write-Warning "A change no longer fits $($latest.Ref). Fix these in ${dir}, then git rebase --continue, then run -Update $($engine.Recipe) -Resume:"
            $files | ForEach-Object { "    $_" }
            exit 3
        }
    } elseif (Test-Path (Join-Path $dir '.git\rebase-merge')) {
        throw "the move is still in progress in ${dir}: finish it with git rebase --continue first"
    }
    if (-not $NoBuild) {
        "Building ($($engine.Build -join ' '))"
        Invoke-Cargo $dir $engine.Build
        if ($engine.Test.Count) { "Testing ($($engine.Test -join ' '))"; Invoke-Cargo $dir $engine.Test }
    }
    if ($manifest) {
        "Refreshing engine-patches\$($engine.Recipe)"
        $made = @{ EngineRoot = $dir; Recipe = $engine.Recipe; Base = $latest.Commit }
        if ($manifest.name) { $made.Name = $manifest.name }
        if ($manifest.sources) { $made.Sources = @($manifest.sources) }
        if ($manifest.bundle) { $made.Bundle = $manifest.bundle }
        & (Join-Path $PSScriptRoot 'make-engine-recipe.ps1') @made
        # The recipe on a clean download of the new version gives the same tree.
        $check = Join-Path ([IO.Path]::GetTempPath()) ('x2win-recipe-check-' + [guid]::NewGuid().ToString('N'))
        try {
            git clone --quiet --no-checkout $dir $check
            git -C $check checkout --quiet --detach $latest.Commit
            & (Join-Path $PSScriptRoot 'apply-engine-fixes.ps1') -EngineRoot $check -Manifest (Join-Path $root "engine-patches\$($engine.Recipe)\manifest.json")
        } finally { Remove-Item -LiteralPath $check -Recurse -Force -ErrorAction SilentlyContinue }
    }
    "Done: $($engine.Recipe) is on $($latest.Ref) with our changes (branch $branch). Play-test it, then commit engine-patches\$($engine.Recipe)."
    exit 0
} catch {
    Write-Warning "$($engine.Recipe): $_"
    exit 1
}
