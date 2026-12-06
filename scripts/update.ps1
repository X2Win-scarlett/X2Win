# X2Win's in-place update, started by the launcher when you accept an update
# (it runs hidden and shows its progress in the launcher's own window).
# It pulls the newest code and rebuilds only what the new code changed:
#   the emulator (and its shaders) when crates\ or Cargo.* changed,
#   Darner when its recipe (engine-patches\darner) or our logo changed,
#   the launcher when launcher\ changed: the running launcher is renamed to
#   "X2Win Launcher.exe.old" and the new one put in its place; it restarts into it.
# Nothing is asked: Setup (scripts\setup.ps1) is the interactive, everything-again route.
#
#   powershell -ExecutionPolicy Bypass -File scripts\update.ps1
#
# Lines for the launcher: "@step <text>", "@note <text>", "@restart", "@done <text>", "@fail <text>".
# Everything else is build output, shown dimmed under the step.
param()
# Not 'Stop': Windows PowerShell turns a build tool's progress on stderr (cargo, git) into a
# terminating error under 2>&1. Every step checks its exit code instead.
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $root
function Say([string]$kind, [string]$text) { Write-Host "@$kind $text" }
# Never a sign-in window or browser: the repository is public, so no credentials are needed.
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User') + ";$env:USERPROFILE\.cargo\bin"

try {
    if (-not (Test-Path (Join-Path $root '.git'))) { throw 'This folder is not a Git download, so it cannot update itself: download it again with git clone.' }
    $game = @(Get-Process victory, darner, 'Play GTA VI' -ErrorAction SilentlyContinue)
    if ($game.Count) { throw 'The game is running: close it, then update.' }
    if (@(git status --porcelain --untracked-files=no).Count) { throw 'Files of X2Win were changed here, so the update would overwrite them. Keep them aside (git stash) and update again.' }

    Say step 'Downloading the changes'
    $old = git rev-parse HEAD
    git @noLogin pull --ff-only --quiet 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { throw 'Could not download the changes (no internet, or this copy has its own commits).' }
    $new = git rev-parse HEAD
    if ($old -eq $new) { Say done 'Already up to date.'; exit 0 }
    $changed = @(git diff --name-only $old $new)
    Say note "$((git rev-list --count "$old..$new")) changes, $($changed.Count) files"
    function Touched([string]$pattern) { [bool]($changed | Where-Object { $_ -match $pattern }) }

    $gameDir = $null
    $toml = Join-Path $root 'victory.toml'
    if (Test-Path $toml) {
        $line = Get-Content $toml | Where-Object { $_ -match "^\s*game_dir\s*=\s*['""](.+)['""]" } | Select-Object -First 1
        if ($line -match "^\s*game_dir\s*=\s*['""](.+)['""]") { $gameDir = $Matches[1] }
    }

    if (Touched '^(crates/|Cargo\.(toml|lock)$|rust-toolchain|\.cargo/)') {
        Say step 'Building the emulator'
        cargo build --locked --profile diag -p victory --features diagnostics 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) { throw 'The emulator did not build.' }
        if ($gameDir -and (Test-Path (Join-Path $gameDir 'game_scarlett_master.exe'))) {
            Say step 'Translating the shaders again'
            & (Join-Path $root 'target\diag\victory.exe') shaders $gameDir 2>&1 | ForEach-Object { "$_" }
            if ($LASTEXITCODE -ne 0) { Say note 'Some shaders did not translate; the game makes them as it goes.' }
        }
    }

    $engine = Join-Path $root 'engines\darner'
    if ((Test-Path (Join-Path $engine '.git')) -and (Touched '^(engine-patches/darner/|scripts/(make-icon|apply-engine-fixes)\.ps1$|launcher/logo/)')) {
        $recipe = Get-Content (Join-Path $root 'engine-patches\darner\manifest.json') -Raw -ErrorAction Stop | ConvertFrom-Json
        $build = $true
        if ((git -C $engine rev-parse 'HEAD^{tree}') -ne $recipe.result_tree) {
            # Only a checkout Setup made from the recipe is moved to the new recipe; one with
            # its own changes is somebody's work and stays as it is.
            $subject = git -C $engine log -1 --format=%s
            $clean = @(git -C $engine status --porcelain).Count -eq 0
            if ($clean -and $subject -eq 'Apply the verified X2Win source recipe (provenance: engine-patches/darner)') {
                Say step 'Moving Darner to the new recipe'
                $before = git -C $engine rev-parse HEAD
                git -C $engine cat-file -e "$($recipe.base_commit)^{commit}" 2>$null
                if ($LASTEXITCODE -ne 0) {
                    # The same places Setup downloads from (scripts\setup.ps1).
                    foreach ($src in 'https://git.gtahub.st/TrustNo1/Darner.git', 'https://github.com/tyr0nsur/Darner.git', 'https://codefloe.com/TrustNo1/Darner') {
                        git @noLogin -C $engine fetch --quiet $src $recipe.base_commit 2>&1 | ForEach-Object { "$_" }
                        if ($LASTEXITCODE -eq 0) { break }
                    }
                }
                try {
                    git -C $engine checkout --quiet --detach $recipe.base_commit
                    if ($LASTEXITCODE -ne 0) { throw 'the new source base could not be downloaded' }
                    powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'apply-engine-fixes.ps1') -EngineRoot $engine 2>&1 | ForEach-Object { "$_" }
                    if ($LASTEXITCODE -ne 0) { throw 'the new recipe did not apply' }
                } catch {
                    git -C $engine checkout --quiet --force --detach $before
                    Say note "Darner kept its earlier version ($_)."
                    $build = $false
                }
            } else {
                Say note 'Darner here has its own changes: kept as it is, and not rebuilt.'
                $build = $false
            }
        }
        if ($build) {
            Say step 'Building Darner (the NVIDIA engine, about 10 minutes)'
            $icon = Join-Path $root 'target\x2win-icon\x2win.ico'
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'make-icon.ps1') -Out $icon 2>&1 | ForEach-Object { "$_" }
            $env:DARNER_ICON = $icon
            Push-Location $engine
            try { cargo build --locked --release -p darner 2>&1 | ForEach-Object { "$_" } } finally { Pop-Location; Remove-Item Env:DARNER_ICON -ErrorAction SilentlyContinue }
            if ($LASTEXITCODE -ne 0) { Say note 'Darner did not build: the earlier build stays.' }
        }
    }

    $restart = $false
    if (Touched '^(launcher/|crates/victory-gpu/src/controls\.rs$|scripts/build-launcher\.ps1$)') {
        Say step 'Building the launcher'
        # It skips programs that are running; the running launcher is swapped below.
        # In its own process: it runs with 'Stop' and must not see this script's redirection.
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'build-launcher.ps1') 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) { throw 'The launcher did not build.' }
        $built = Join-Path $root 'launcher\target\release\x2win-launcher.exe'
        $launcher = Join-Path $root 'X2Win Launcher.exe'
        if ((Test-Path $launcher) -and (Get-FileHash $built).Hash -ne (Get-FileHash $launcher).Hash) {
            # Windows lets a running program be renamed (not overwritten): the old one
            # keeps running from the new name until it closes; the next start removes it.
            Remove-Item "$launcher.old" -Force -ErrorAction SilentlyContinue
            Move-Item -LiteralPath $launcher -Destination "$launcher.old" -Force -ErrorAction Stop
            try { Copy-Item -LiteralPath $built -Destination $launcher -Force -ErrorAction Stop }
            catch { Move-Item -LiteralPath "$launcher.old" -Destination $launcher -Force; throw }
            $restart = $true
        }
    }
    if ($restart) { Say restart 'The launcher restarts into the new version.' }
    Say done 'Updated.'
} catch {
    Say fail "$($_.Exception.Message)"
    exit 1
}
