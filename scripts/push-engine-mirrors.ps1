# Keeps X2Win's own mirror of every engine source it builds from, on X2Win's GitHub repository, so
# Setup, the updater and the launcher can still get an engine when every upstream link is gone.
# For each recipe (engine-patches\<recipe>\manifest.json) the pinned upstream commit, and the commit
# of its extra source, is pushed to the hidden ref refs/mirror/<bundle>/<commit> (a normal clone of
# X2Win does not download these refs). scripts\get-engine.ps1, upgrade-engine.ps1 and
# engine-extra.ps1 fetch from there as their last place. The commits come from the checkouts on this
# PC (engines\*, upstream-*\*) or this PC's safety copies (scripts\save-sources.ps1).
# For maintainers, with push access to the repository; run after a recipe moves:
#
#   powershell -ExecutionPolicy Bypass -File scripts\push-engine-mirrors.ps1
param([switch]$DryRun)
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

# What to mirror: (bundle name, commit) of each recipe and of its extra source.
$wanted = [ordered]@{}
foreach ($m in Get-ChildItem (Join-Path $root 'engine-patches') -Recurse -Filter manifest.json) {
    $plan = Get-Content -LiteralPath $m.FullName -Raw | ConvertFrom-Json
    $bundle = if ($plan.bundle) { $plan.bundle } else { 'darner' }
    if ($plan.base_commit) { $wanted["$bundle/$($plan.base_commit)"] = $m.Directory.Name }
    if ($plan.extra -and $plan.extra.commit) { $wanted["$($plan.extra.bundle)/$($plan.extra.commit)"] = "$($m.Directory.Name) (extra)" }
}

# Where the commits may be on this PC.
$places = @(Get-ChildItem (Join-Path $root 'engines') -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName '.git') } | ForEach-Object FullName)
$places += @(Get-ChildItem $root -Directory -Filter 'upstream-*' -ErrorAction SilentlyContinue | ForEach-Object { Get-ChildItem $_.FullName -Directory } | Where-Object { Test-Path (Join-Path $_.FullName '.git') } | ForEach-Object FullName)
$places += @(Get-ChildItem (Join-Path $env:LOCALAPPDATA 'x2win\sources') -Filter '*.bundle' -ErrorAction SilentlyContinue | ForEach-Object FullName)

$there = @{}
git -C $root ls-remote origin 'refs/mirror/*' 2>$null | ForEach-Object { $there[($_ -split "`t")[1]] = $true }

$failed = 0
foreach ($key in $wanted.Keys) {
    $ref = "refs/mirror/$key"
    $commit = ($key -split '/')[-1]
    if ($there[$ref]) { Write-Host "  $($wanted[$key]): $ref is mirrored already."; continue }
    git -C $root cat-file -e "$commit^{commit}" 2>$null
    $have = $LASTEXITCODE -eq 0
    foreach ($place in $places) {
        if ($have) { break }
        if ($place -like '*.bundle') {
            git -C $root fetch --quiet --no-tags $place "refs/*:refs/x2win-mirror-stage/*" 2>$null
        } else {
            git -C $place cat-file -e "$commit^{commit}" 2>$null
            if ($LASTEXITCODE -ne 0) { continue }
            git -C $place update-ref refs/x2win-mirror-stage/pin $commit
            git -C $root fetch --quiet --no-tags $place "refs/x2win-mirror-stage/pin:refs/x2win-mirror-stage/pin"
            git -C $place update-ref -d refs/x2win-mirror-stage/pin
        }
        git -C $root cat-file -e "$commit^{commit}" 2>$null
        $have = $LASTEXITCODE -eq 0
    }
    if (-not $have) { Write-Host "  $($wanted[$key]): $commit is not on this PC; not mirrored." -ForegroundColor Yellow; $failed++; continue }
    git -C $root update-ref $ref $commit
    if ($DryRun) { Write-Host "  $($wanted[$key]): would push $ref"; continue }
    git -C $root push --quiet origin "${ref}:${ref}"
    if ($LASTEXITCODE -eq 0) { Write-Host "  $($wanted[$key]): pushed $ref" -ForegroundColor Green }
    else { Write-Host "  $($wanted[$key]): the push of $ref failed." -ForegroundColor Yellow; $failed++ }
}
# The staging refs only carried objects here.
git -C $root for-each-ref --format='%(refname)' 'refs/x2win-mirror-stage/' | ForEach-Object { git -C $root update-ref -d $_ }
exit $(if ($failed) { 1 } else { 0 })
