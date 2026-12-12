# X2Win's in-place update, started by the launcher when you accept an update
# (it runs hidden and shows its progress in the launcher's own window).
# It pulls the newest code and rebuilds only what the new code changed:
#   the emulator (and its shaders) when crates\ or Cargo.* changed,
#   Darner when its recipe (engine-patches\darner) or our logo changed,
#   X2Win CNF when its recipe (engine-patches\cnf-x2win) or our logo changed,
#   X2Win Vodka, Vodka RDNA and LarpCity (AMD) when their recipes changed; on an AMD card
#   with no AMD engine yet, LarpCity (AMD) (the automatic engine there) is downloaded and built,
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
    $game = @(Get-Process victory, darner, larp, vodka, 'Play GTA VI' -ErrorAction SilentlyContinue)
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

    if (Touched '^(crates/|apps/|Cargo\.(toml|lock)$|rust-toolchain|\.cargo/|launcher/logo/symbol-)') {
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
        Say step 'Checking Darner against the new recipe'
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'upgrade-engine.ps1') -EngineRoot $engine 2>&1 | ForEach-Object { "$_" }
        $build = $LASTEXITCODE -eq 0
        if ($LASTEXITCODE -eq 2) { Say note 'Darner here has its own changes: kept as it is, and not rebuilt.' }
        elseif (-not $build) { Say note 'Darner kept its earlier version (the new recipe could not be applied).' }
        if ($build) {
            Say step 'Building Darner (the NVIDIA engine, about 10 minutes)'
            $icon = Join-Path $root 'target\x2win-icon\x2win.ico'
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'make-icon.ps1') -Out $icon 2>&1 | ForEach-Object { "$_" }
            $env:DARNER_ICON = $icon; $env:DARNER_PRODUCT_NAME = 'X2Win (NVIDIA)'
            Push-Location $engine
            try { cargo build --locked --release -p darner 2>&1 | ForEach-Object { "$_" } } finally { Pop-Location; Remove-Item Env:DARNER_ICON, Env:DARNER_PRODUCT_NAME -ErrorAction SilentlyContinue }
            if ($LASTEXITCODE -ne 0) { Say note 'Darner did not build: the earlier build stays.' }
        }
    }

    # X2Win CNF, the same way: only a checkout Setup made from the recipe moves and is rebuilt.
    $cnf = Join-Path $root 'engines\cnf'
    if ((Test-Path (Join-Path $cnf '.git')) -and (Touched '^(engine-patches/cnf-x2win/|scripts/(make-icon|apply-engine-fixes|upgrade-engine)\.ps1$|launcher/logo/)')) {
        Say step 'Checking X2Win CNF against the new recipe'
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'upgrade-engine.ps1') -EngineRoot $cnf -Recipe cnf-x2win 2>&1 | ForEach-Object { "$_" }
        $build = $LASTEXITCODE -eq 0
        if ($LASTEXITCODE -eq 2) { Say note 'X2Win CNF here has its own changes: kept as it is, and not rebuilt.' }
        elseif (-not $build) { Say note 'X2Win CNF kept its earlier version (the new recipe could not be applied).' }
        if ($build) {
            Say step 'Building X2Win CNF (about 10 minutes)'
            $icon = Join-Path $root 'target\x2win-icon\x2win.ico'
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'make-icon.ps1') -Out $icon 2>&1 | ForEach-Object { "$_" }
            $env:LARP_ICON = $icon; $env:LARP_PRODUCT_NAME = 'X2Win CNF'
            Push-Location $cnf
            try { cargo build --locked --release -p larp 2>&1 | ForEach-Object { "$_" } } finally { Pop-Location; Remove-Item Env:LARP_ICON, Env:LARP_PRODUCT_NAME -ErrorAction SilentlyContinue }
            if ($LASTEXITCODE -ne 0) { Say note 'X2Win CNF did not build: the earlier build stays.' }
        }
    }

    # X2Win Vodka, the same way (engines\vodka-x2win, engine-patches\vodka-x2win).
    $vodka = Join-Path $root 'engines\vodka-x2win'
    if ((Test-Path (Join-Path $vodka '.git')) -and (Touched '^(engine-patches/vodka-x2win/|scripts/(make-icon|apply-engine-fixes|upgrade-engine)\.ps1$|launcher/logo/)')) {
        Say step 'Checking X2Win Vodka against the new recipe'
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'upgrade-engine.ps1') -EngineRoot $vodka -Recipe vodka-x2win 2>&1 | ForEach-Object { "$_" }
        $build = $LASTEXITCODE -eq 0
        if ($LASTEXITCODE -eq 2) { Say note 'X2Win Vodka here has its own changes: kept as it is, and not rebuilt.' }
        elseif (-not $build) { Say note 'X2Win Vodka kept its earlier version (the new recipe could not be applied).' }
        if ($build) {
            Say step 'Building X2Win Vodka (about 10 minutes)'
            $icon = Join-Path $root 'target\x2win-icon\x2win.ico'
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'make-icon.ps1') -Out $icon 2>&1 | ForEach-Object { "$_" }
            $env:LARP_ICON = $icon; $env:LARP_PRODUCT_NAME = 'X2Win VODKA'
            Push-Location $vodka
            try { cargo build --locked --release -p larp 2>&1 | ForEach-Object { "$_" } } finally { Pop-Location; Remove-Item Env:LARP_ICON, Env:LARP_PRODUCT_NAME -ErrorAction SilentlyContinue }
            if ($LASTEXITCODE -ne 0) { Say note 'X2Win Vodka did not build: the earlier build stays.' }
        }
    }

    # LarpCity's own builds and Vodka RDNA (engines\larpcity-amd, engines\vodka-rdna,
    # engines\larpcity-nvidia): a checkout Setup made moves to the new recipe and is rebuilt. On an
    # AMD (or other) card with no AMD engine yet, LarpCity (AMD), the automatic engine there, is
    # downloaded and built (the old X2Win (AMD) no longer reaches the game). LarpCity (NVIDIA) is a
    # choice on NVIDIA cards, downloaded only by Setup when asked.
    . (Join-Path $PSScriptRoot 'detect.ps1')
    $vendor = (Get-PcInfo).Gpu.Vendor
    $amdEngines = @(
        @{ Recipe = 'larpcity-amd'; Dir = 'engines\larpcity-amd'; Name = 'LarpCity (AMD)'; Exe = 'larp.exe'; Runtimes = @('D3D12', 'FSR'); Amd = $true },
        @{ Recipe = 'vodka-rdna'; Dir = 'engines\vodka-rdna'; Name = 'Vodka RDNA'; Exe = 'vodka.exe'; Runtimes = @('D3D12', 'FSR'); Amd = $true },
        @{ Recipe = 'larpcity-nvidia'; Dir = 'engines\larpcity-nvidia'; Name = 'LarpCity (NVIDIA)'; Exe = 'larp.exe'; Runtimes = @(); Amd = $false }
    )
    $anyAmd = [bool]($amdEngines | Where-Object { $_.Amd -and (Test-Path (Join-Path (Join-Path $root $_.Dir) '.git')) })
    foreach ($amd in $amdEngines) {
        $dir = Join-Path $root $amd.Dir
        $build = $false
        if (Test-Path (Join-Path $dir '.git')) {
            if (-not (Touched "^(engine-patches/$($amd.Recipe)/|scripts/(apply-engine-fixes|upgrade-engine|engine-extra)\.ps1$)")) { continue }
            Say step "Checking $($amd.Name) against the new recipe"
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'upgrade-engine.ps1') -EngineRoot $dir -Recipe $amd.Recipe 2>&1 | ForEach-Object { "$_" }
            $build = $LASTEXITCODE -eq 0
            if ($LASTEXITCODE -eq 2) { Say note "$($amd.Name) here has its own changes: kept as it is, and not rebuilt." }
            elseif (-not $build) { Say note "$($amd.Name) kept its earlier version (the new recipe could not be applied)." }
        } elseif ($vendor -ne 'nvidia' -and -not $anyAmd -and $amd.Recipe -eq 'larpcity-amd' -and -not (Test-Path -LiteralPath $dir)) {
            Say step "Downloading $($amd.Name), the engine for AMD cards (open source, GPL-3.0)"
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'get-engine.ps1') -Recipe $amd.Recipe -EngineRoot $dir 2>&1 | ForEach-Object { "$_" }
            $build = $LASTEXITCODE -eq 0
            if (-not $build) { Say note "$($amd.Name) could not be downloaded: Setup & Update can try again." }
        }
        if ($build) {
            Say step "Building $($amd.Name) (about 10-20 minutes)"
            Push-Location $dir
            try { cargo build --locked --release -p larp 2>&1 | ForEach-Object { "$_" } } finally { Pop-Location }
            if ($LASTEXITCODE -ne 0) { Say note "$($amd.Name) did not build: the earlier build stays." }
            $release = Join-Path $dir 'target\release'
            if ($amd.Runtimes.Count -and (Test-Path (Join-Path $release $amd.Exe))) {
                $fetch = Join-Path $dir 'scripts\get-runtimes.ps1'
                if (-not (Test-Path -LiteralPath $fetch)) { $fetch = Join-Path $PSScriptRoot 'get-runtimes.ps1' }
                & $fetch -Components $amd.Runtimes -Destination $release 2>&1 | ForEach-Object { "$_" }
            }
        }
    }

    $restart = $false
    if (Touched '^(launcher/|crates/victory-gpu/src/controls\.rs$|scripts/build-launcher\.ps1$)') {
        Say step 'Building the launcher'
        $launcher = Join-Path $root 'X2Win Launcher.exe'
        $was = if (Test-Path $launcher) { (Get-FileHash $launcher).Hash }
        # In its own process: it runs with 'Stop' and must not see this script's redirection.
        # It swaps in the new programs even while they run (see build-launcher.ps1).
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'build-launcher.ps1') 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) { throw 'The launcher did not build.' }
        $restart = (Test-Path $launcher) -and (Get-FileHash $launcher).Hash -ne $was
    }
    if ($restart) { Say restart 'The launcher restarts into the new version.' }
    Say done 'Updated.'
} catch {
    Say fail "$($_.Exception.Message)"
    exit 1
}
