# Keeps a private safety copy of the outside sources X2Win builds from, so this PC can still
# set up and rebuild everything if a host takes them down: the exact Darner commit of the
# recipe (engine-patches\darner) and the reviewed ViceHook commit (mods\x2win-assist).
# The copies are Git bundles in %LOCALAPPDATA%\x2win\sources, made from the checkouts already
# on this PC. Nothing is uploaded; Setup, the updater and build-assist read them when every
# online source fails. Run by setup.ps1; safe to run any time.
#
#   powershell -ExecutionPolicy Bypass -File scripts\save-sources.ps1
param()
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$dir = Join-Path $env:LOCALAPPDATA 'x2win\sources'
New-Item -ItemType Directory -Force -Path $dir | Out-Null

# One bundle per source, holding every ref of the checkout (the pinned commit among them).
# Written beside the old one and swapped in only once a clone of it has the pinned commit.
function Save-Bundle([string]$repo, [string]$name, [string]$commit) {
    git -C $repo rev-parse --git-dir *> $null
    if ($LASTEXITCODE -ne 0) { return $false }
    if ((git -C $repo rev-parse --is-shallow-repository) -eq 'true') { Write-Host "  $name`: $repo is a shallow download; not usable."; return $false }
    git -C $repo cat-file -e "$commit^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0) { Write-Host "  $name`: $repo lacks the pinned commit; not saved."; return $false }
    $out = Join-Path $dir "$name.bundle"
    $new = "$out.new"
    # A ref for the pinned commit, so the bundle carries it even from a checkout that moved on.
    git -C $repo update-ref "refs/x2win/pinned-$name" $commit
    git -C $repo bundle create --quiet $new --all 2>$null
    git -C $repo update-ref -d "refs/x2win/pinned-$name"
    $check = Join-Path $dir ".check-$name-$PID"
    git clone --quiet --bare $new $check 2>$null
    $ok = $LASTEXITCODE -eq 0
    if ($ok) { git -C $check cat-file -e "$commit^{commit}" 2>$null; $ok = $LASTEXITCODE -eq 0 }
    if (Test-Path -LiteralPath $check) { Remove-Item -LiteralPath $check -Recurse -Force }
    if (-not $ok) { Remove-Item $new -ErrorAction SilentlyContinue; Write-Host "  $name`: the copy did not check out; the earlier one stays."; return $false }
    Move-Item -LiteralPath $new -Destination $out -Force
    Write-Host ("  $name`: saved ({0:N0} MB)" -f ((Get-Item $out).Length / 1MB))
    return $true
}

$recipe = Get-Content (Join-Path $root 'engine-patches\darner\manifest.json') -Raw | ConvertFrom-Json
$null = Save-Bundle (Join-Path $root 'engines\darner') 'darner' $recipe.base_commit

# ViceHook: a full checkout on this PC if there is one (build-assist's are shallow), else one
# full download of its source while the repository is still up.
$assist = Get-Content (Join-Path $root 'mod-patches\vicehook-runtime-tls.json') -Raw | ConvertFrom-Json
$hookCommit = $assist.reviewed_source_commit
$saved = $false
foreach ($candidate in Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'x2win\mod-build') -Directory -Filter 'vicehook-*' -ErrorAction SilentlyContinue |
         Where-Object { $_.Name -notlike '*-build-*' }) {
    if ((git -C $candidate.FullName rev-parse --is-shallow-repository 2>$null) -eq 'false') {
        if (Save-Bundle $candidate.FullName 'vicehook' $hookCommit) { $saved = $true; break }
    }
}
if (-not $saved) {
    $tmp = Join-Path $dir ".vicehook-download-$PID"
    $env:GIT_TERMINAL_PROMPT = '0'
    git -c credential.helper= clone --quiet --bare 'https://github.com/0x000NULL/vicehook.git' $tmp 2>$null
    if ($LASTEXITCODE -eq 0) { $null = Save-Bundle $tmp 'vicehook' $hookCommit }
    elseif (Test-Path (Join-Path $dir 'vicehook.bundle')) { Write-Host '  vicehook: offline or gone; the earlier copy stays.' }
    else { Write-Host '  vicehook: offline or gone, and no copy yet.' }
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
}
