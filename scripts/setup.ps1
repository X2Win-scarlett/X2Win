# X2Win setup: everything from a fresh download to a launcher on the desktop.
# Run it again any time to update (it pulls the newest code first).
#
#   powershell -ExecutionPolicy Bypass -File scripts\setup.ps1 [-GameDir <folder of your game>] [-NoUpdate]
#
# 1. checks this PC (64-bit Windows, a CPU with AVX2, Git, Rust, the MSVC build tools)
#    and offers to install what is missing with winget;
# 2. asks for the folder of YOUR copy of the game and writes victory.toml;
# 3. pulls the newest code (unless -NoUpdate), builds the emulator; on a PC
#    with an NVIDIA card it also downloads and builds Darner (asked first;
#    VIctory-NVIDIA's continuation) into engines\darner, which the launcher plays with there;
# 4. translates every shader ahead of time (a few minutes, once per update);
# 5. builds X2Win Launcher.exe and Play GTA VI.exe with the game's icon
#    (made from your own files), puts the launcher on the desktop and both
#    programs in the Start menu.
# Nothing of the game is downloaded or uploaded: you supply it.
param([string]$GameDir, [switch]$NoUpdate)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $root
function Step($text) { Write-Host ""; Write-Host "== $text" -ForegroundColor Magenta }
function Ok($text) { Write-Host "   $text" -ForegroundColor Green }
function Warn($text) { Write-Host "   $text" -ForegroundColor Yellow }
function Ask($text) { (Read-Host "   $text [Y/n]") -notmatch '^[nN]' }
function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User') + ";$env:USERPROFILE\.cargo\bin"
    # A tool installed just now is found without opening a new window.
    foreach ($git in "$env:ProgramFiles\Git\cmd", "$env:LOCALAPPDATA\Programs\Git\cmd") {
        if (Test-Path -LiteralPath (Join-Path $git 'git.exe')) { $env:Path += ";$git" }
    }
}

Write-Host ""
Write-Host "  X2WIN SETUP  -  GTA VI (Xbox Series version) on PC" -ForegroundColor Magenta
Write-Host "  You need your own copy of the game. Not affiliated with Rockstar Games." -ForegroundColor DarkGray

Step "Checking this PC"
if (-not [Environment]::Is64BitOperatingSystem) { throw "64-bit Windows is needed." }
Add-Type -Namespace X2Win -Name Cpu -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool IsProcessorFeaturePresent(uint f);'
if (-not [X2Win.Cpu]::IsProcessorFeaturePresent(40)) { throw "This CPU has no AVX2, which the emulator needs." }
Ok "64-bit Windows, CPU with AVX2"
. (Join-Path $PSScriptRoot 'detect.ps1')
$pc = Get-PcInfo
Ok "$($pc.Gpu.Name) ($($pc.Gpu.VramGB) GB), $($pc.RamGB) GB of RAM"
if ($pc.RamGB -lt 30) { Warn "Under 32 GB of RAM: expect it to be slow (the game uses 20 GB or more). Close other programs while playing." }
if ($pc.Gpu.VramGB -lt 8) { Warn "Under 8 GB of graphics memory: expect it to be slow." }

Refresh-Path
$winget = Get-Command winget -ErrorAction SilentlyContinue
function Need($command, $name, $id) {
    if (Get-Command $command -ErrorAction SilentlyContinue) { Ok "$name found"; return }
    Warn "$name is missing."
    if (-not $winget) { throw "Install $name, then run setup again." }
    if (-not (Ask "Install $name now with winget?")) { throw "$name is needed." }
    winget install --id $id -e --accept-package-agreements --accept-source-agreements
    Refresh-Path
    if (-not (Get-Command $command -ErrorAction SilentlyContinue)) { throw "$name was installed but is not found yet: close this window and double-click Setup X2Win in the X2Win folder." }
}
Need git 'Git' 'Git.Git'
Need rustup 'Rust (rustup)' 'Rustlang.Rustup'
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$msvc = (Test-Path $vswhere) -and (& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
if ($msvc) { Ok "MSVC build tools found" } else {
    Warn "The MSVC build tools (C++ for Windows) are missing."
    if (-not $winget -or -not (Ask "Install the Visual Studio 2022 Build Tools with C++ now (a few GB)?")) { throw "The MSVC build tools are needed." }
    winget install --id Microsoft.VisualStudio.2022.BuildTools -e --accept-package-agreements --accept-source-agreements `
        --override "--quiet --wait --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
}

Step "Your copy of the game"
$toml = Join-Path $root 'victory.toml'
if (-not $GameDir -and (Test-Path $toml)) {
    $line = Get-Content $toml | Where-Object { $_ -match "^\s*game_dir\s*=\s*['""](.+)['""]" } | Select-Object -First 1
    if ($line -match "^\s*game_dir\s*=\s*['""](.+)['""]") { $GameDir = $Matches[1] }
}
while (-not $GameDir -or -not (Test-Path (Join-Path $GameDir 'game_scarlett_master.exe'))) {
    if ($GameDir) { Warn "No game_scarlett_master.exe in $GameDir" }
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Choose the folder of YOUR copy of the game (the one with game_scarlett_master.exe)'
    if ($dialog.ShowDialog() -ne 'OK') { throw "No game folder chosen." }
    $GameDir = $dialog.SelectedPath
}
$GameDir = (Resolve-Path $GameDir).Path
if ($GameDir.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { throw "Keep the game outside this folder ($root): the tools refuse it inside." }
Ok "Game: $GameDir"
$data = Join-Path $env:LOCALAPPDATA 'x2win'
if (-not (Test-Path $toml)) {
    @"
# Written by scripts\setup.ps1. Every path must be outside this repository.
[paths]
game_dir = '$GameDir'
cache_dir = '$data\cache'
data_dir = '$data\data'
test_titles = []
"@ | ForEach-Object { [IO.File]::WriteAllText($toml, $_, (New-Object Text.UTF8Encoding $false)) }
    Ok "victory.toml written (cache and saves in $data)"
} else {
    $lines = (Get-Content $toml) -replace "^\s*game_dir\s*=.*", "game_dir = '$GameDir'"
    # Without a byte-order mark: the emulator's TOML reader takes plain UTF-8.
    [IO.File]::WriteAllLines($toml, [string[]]$lines, (New-Object Text.UTF8Encoding $false))
    Ok "victory.toml kept (game_dir updated)"
}

if (-not $NoUpdate -and (Test-Path (Join-Path $root '.git'))) {
    Step "Getting the newest version"
    # No sign-in prompt: the repository is public, and a removed one would otherwise ask for a login.
    $env:GIT_TERMINAL_PROMPT = '0'
    git -c credential.helper= -c credential.interactive=never pull --ff-only
    if ($LASTEXITCODE -ne 0) { Warn "Could not update (offline, local changes, or the repository is gone); building what is here." }
}

Step "Building the emulator (the first time takes 5-15 minutes)"
cargo build --locked --profile diag -p victory --features diagnostics
if ($LASTEXITCODE -ne 0) { throw "The build failed: see the messages above." }
Ok "Built target\diag\victory.exe"

$engineRecipe = Get-Content (Join-Path $root 'engine-patches\darner\manifest.json') -Raw | ConvertFrom-Json
$nvidiaEngineCommit = $engineRecipe.base_commit # source base plus the verified local fix recipe
# Current maintained home, followed by the independently hosted source mirror.
# Fetching the pinned commit below verifies the source identity, whatever the host.
$nvidiaEngineSources = @('https://git.gtahub.st/TrustNo1/Darner.git', 'https://github.com/tyr0nsur/Darner.git', 'https://codefloe.com/TrustNo1/Darner')
# Last: this PC's own safety copy (scripts\save-sources.ps1), for when every host is gone.
$savedDarner = Join-Path $env:LOCALAPPDATA 'x2win\sources\darner.bundle'
if (Test-Path -LiteralPath $savedDarner) { $nvidiaEngineSources += $savedDarner }
if ($pc.Gpu.Vendor -eq 'nvidia') {
    Step "The NVIDIA engine (Darner: the launcher plays with it on NVIDIA cards)"
    $engine = Join-Path $root 'engines\darner'
    $downloadedEngine = $false
    # A deleted GitHub repo asks for a sign-in instead of saying it is gone: never ask, just fail and try the next.
    $env:GIT_TERMINAL_PROMPT = '0'
    $noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
    if (-not (Test-Path (Join-Path $engine '.git'))) {
        if (Test-Path -LiteralPath $engine) {
            Warn "Keeping the existing non-Git folder $engine intact. Move it before installing Darner here."
        } elseif (Ask "Download Darner's source (open source, GPL-3.0) and build it (5-15 minutes)?") {
            $engineParent = [IO.Path]::GetFullPath((Split-Path -Parent $engine))
            New-Item -ItemType Directory -Force -Path $engineParent | Out-Null
            foreach ($src in $nvidiaEngineSources) {
                $pendingEngine = Join-Path $engineParent ('.darner-fetch-' + [guid]::NewGuid().ToString('N'))
                try {
                    git @noLogin clone -- $src $pendingEngine
                    if ($LASTEXITCODE -ne 0) { throw 'clone failed' }
                    git -C $pendingEngine cat-file -e "$nvidiaEngineCommit^{commit}" 2>$null
                    if ($LASTEXITCODE -ne 0) {
                        git @noLogin -C $pendingEngine fetch --quiet origin $nvidiaEngineCommit
                        if ($LASTEXITCODE -ne 0) { throw 'pinned commit unavailable' }
                    }
                    git -C $pendingEngine checkout --quiet --detach $nvidiaEngineCommit
                    if ($LASTEXITCODE -ne 0 -or (git -C $pendingEngine rev-parse HEAD) -ne $nvidiaEngineCommit) {
                        throw 'pinned source verification failed'
                    }
                    & (Join-Path $PSScriptRoot 'apply-engine-fixes.ps1') -EngineRoot $pendingEngine
                    if (Test-Path -LiteralPath $engine) { throw 'destination appeared during download' }
                    Move-Item -LiteralPath $pendingEngine -Destination $engine
                    $downloadedEngine = $true
                    break
                } catch {
                    Warn "Could not obtain the tested source from ${src}: $_; trying the next place."
                } finally {
                    # Delete only the unique staging directory created by this attempt.
                    if (Test-Path -LiteralPath $pendingEngine) {
                        $resolvedPending = (Resolve-Path -LiteralPath $pendingEngine).ProviderPath
                        if ([IO.Path]::GetDirectoryName($resolvedPending) -ne $engineParent -or
                            [IO.Path]::GetFileName($resolvedPending) -notlike '.darner-fetch-*') {
                            throw "Refusing cleanup outside the engine staging folder: $resolvedPending"
                        }
                        Remove-Item -LiteralPath $resolvedPending -Recurse -Force
                    }
                }
            }
            if (-not (Test-Path (Join-Path $engine '.git'))) { Warn "Could not download it anywhere: the launcher plays with X2Win's own." }
        }
    }
    if (Test-Path (Join-Path $engine '.git')) {
        if ($downloadedEngine) {
            if ((git -C $engine rev-parse 'HEAD^{tree}') -ne $engineRecipe.result_tree) {
                throw 'Fresh engine source no longer matches the verified X2Win recipe.'
            }
        } else {
            # A checkout Setup made moves to the current recipe; one with its own changes is kept.
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'upgrade-engine.ps1') -EngineRoot $engine
            if ($LASTEXITCODE -eq 0) { Ok "Darner's source is on the current X2Win recipe" }
            elseif ($LASTEXITCODE -eq 2) { Ok "Keeping the installed Darner source and its own changes; Setup rebuilds this checkout." }
            else { Warn "Darner could not move to the new recipe: rebuilding the version it has." }
        }
        # X2Win's logo as the program's icon (engine-patches\darner: DARNER_ICON).
        $icon = Join-Path $root 'target\x2win-icon\x2win.ico'
        & (Join-Path $PSScriptRoot 'make-icon.ps1') -Out $icon
        $env:DARNER_ICON = $icon; $env:DARNER_PRODUCT_NAME = 'X2Win (NVIDIA)'
        Push-Location $engine
        try { cargo build --locked --release -p darner } finally { Pop-Location; Remove-Item Env:DARNER_ICON, Env:DARNER_PRODUCT_NAME -ErrorAction SilentlyContinue }
        if ($LASTEXITCODE -eq 0) { Ok "Built engines\darner: the launcher plays with it here (Settings > Engine changes that)" }
        else { Warn "Darner did not build: the launcher plays with X2Win's own." }
    }
}

# X2Win CNF: LarpCity's source at the commit our recipe was made on, plus our verified patches
# (engine-patches\cnf-x2win, made by scripts\make-engine-recipe.ps1), built into engines\cnf.
$cnfRecipe = Get-Content (Join-Path $root 'engine-patches\cnf-x2win\manifest.json') -Raw | ConvertFrom-Json
$cnfSources = @($cnfRecipe.sources)
$savedLarp = Join-Path $env:LOCALAPPDATA "x2win\sources\$($cnfRecipe.bundle).bundle"
if (Test-Path -LiteralPath $savedLarp) { $cnfSources += $savedLarp }
if ($pc.Gpu.Vendor -eq 'nvidia') {
    Step "X2Win CNF (LarpCity with X2Win's changes: the launcher's other NVIDIA engine)"
    $cnf = Join-Path $root 'engines\cnf'
    $downloadedCnf = $false
    $env:GIT_TERMINAL_PROMPT = '0'
    $noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
    if (-not (Test-Path (Join-Path $cnf '.git'))) {
        if (Test-Path -LiteralPath $cnf) {
            Warn "Keeping the existing non-Git folder $cnf intact. Move it before installing X2Win CNF here."
        } elseif (Ask "Download LarpCity's source (open source, GPL-3.0) and build X2Win CNF (5-15 minutes)?") {
            $cnfParent = [IO.Path]::GetFullPath((Split-Path -Parent $cnf))
            New-Item -ItemType Directory -Force -Path $cnfParent | Out-Null
            foreach ($src in $cnfSources) {
                $pendingCnf = Join-Path $cnfParent ('.cnf-fetch-' + [guid]::NewGuid().ToString('N'))
                try {
                    git @noLogin clone -- $src $pendingCnf
                    if ($LASTEXITCODE -ne 0) { throw 'clone failed' }
                    git -C $pendingCnf cat-file -e "$($cnfRecipe.base_commit)^{commit}" 2>$null
                    if ($LASTEXITCODE -ne 0) {
                        git @noLogin -C $pendingCnf fetch --quiet origin $cnfRecipe.base_commit
                        if ($LASTEXITCODE -ne 0) { throw 'pinned commit unavailable' }
                    }
                    git -C $pendingCnf checkout --quiet --detach $cnfRecipe.base_commit
                    if ($LASTEXITCODE -ne 0 -or (git -C $pendingCnf rev-parse HEAD) -ne $cnfRecipe.base_commit) {
                        throw 'pinned source verification failed'
                    }
                    & (Join-Path $PSScriptRoot 'apply-engine-fixes.ps1') -EngineRoot $pendingCnf -Manifest (Join-Path $root 'engine-patches\cnf-x2win\manifest.json')
                    if (Test-Path -LiteralPath $cnf) { throw 'destination appeared during download' }
                    Move-Item -LiteralPath $pendingCnf -Destination $cnf
                    $downloadedCnf = $true
                    break
                } catch {
                    Warn "Could not obtain the tested source from ${src}: $_; trying the next place."
                } finally {
                    # Delete only the unique staging directory created by this attempt.
                    if (Test-Path -LiteralPath $pendingCnf) {
                        $resolvedPending = (Resolve-Path -LiteralPath $pendingCnf).ProviderPath
                        if ([IO.Path]::GetDirectoryName($resolvedPending) -ne $cnfParent -or
                            [IO.Path]::GetFileName($resolvedPending) -notlike '.cnf-fetch-*') {
                            throw "Refusing cleanup outside the engine staging folder: $resolvedPending"
                        }
                        Remove-Item -LiteralPath $resolvedPending -Recurse -Force
                    }
                }
            }
            if (-not (Test-Path (Join-Path $cnf '.git'))) { Warn "Could not download LarpCity anywhere: the launcher plays with the other engines." }
        }
    }
    if (Test-Path (Join-Path $cnf '.git')) {
        $buildCnf = $true
        if ($downloadedCnf) {
            if ((git -C $cnf rev-parse 'HEAD^{tree}') -ne $cnfRecipe.result_tree) {
                throw 'Fresh LarpCity source no longer matches the verified X2Win recipe.'
            }
        } else {
            # A checkout Setup made moves to the current recipe; one with its own changes is kept.
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'upgrade-engine.ps1') -EngineRoot $cnf -Recipe cnf-x2win
            if ($LASTEXITCODE -eq 0) { Ok "X2Win CNF's source is on the current X2Win recipe" }
            elseif ($LASTEXITCODE -eq 2) {
                # Unlike Darner's, not rebuilt: a working copy like this one is built (and its
                # larp.exe sometimes swapped in from another checkout) by whoever works on it.
                Ok "Keeping the installed X2Win CNF source, its own changes and its build as they are."
                $buildCnf = $false
            }
            else { Warn "X2Win CNF could not move to the new recipe: rebuilding the version it has." }
        }
        if ($buildCnf) {
            $icon = Join-Path $root 'target\x2win-icon\x2win.ico'
            & (Join-Path $PSScriptRoot 'make-icon.ps1') -Out $icon
            $env:LARP_ICON = $icon; $env:LARP_PRODUCT_NAME = 'X2Win CNF'
            Push-Location $cnf
            try { cargo build --locked --release -p larp } finally { Pop-Location; Remove-Item Env:LARP_ICON, Env:LARP_PRODUCT_NAME -ErrorAction SilentlyContinue }
            if ($LASTEXITCODE -eq 0) { Ok "Built engines\cnf: X2Win CNF in the launcher (Settings > Engine)" }
            else { Warn "X2Win CNF did not build: the launcher plays with the other engines." }
        }
    }
}

# X2Win Vodka: vodka's source (skuza-oss/vodka, a LarpCity fork, GPL-3.0) at the commit our recipe
# was made on, plus our verified patches (engine-patches\vodka-x2win), built into engines\vodka-x2win,
# with the D3D12 runtime vodka.exe is built for (its scripts\get-runtimes.ps1; the launcher also
# fetches it on Vodka's first start if it is missing).
$vodkaRecipe = Get-Content (Join-Path $root 'engine-patches\vodka-x2win\manifest.json') -Raw | ConvertFrom-Json
$vodkaSources = @($vodkaRecipe.sources)
$savedVodka = Join-Path $env:LOCALAPPDATA "x2win\sources\$($vodkaRecipe.bundle).bundle"
if (Test-Path -LiteralPath $savedVodka) { $vodkaSources += $savedVodka }
if ($pc.Gpu.Vendor -eq 'nvidia') {
    Step "X2Win Vodka (vodka with X2Win's changes: another NVIDIA engine in the launcher)"
    $vodka = Join-Path $root 'engines\vodka-x2win'
    $downloadedVodka = $false
    $env:GIT_TERMINAL_PROMPT = '0'
    $noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
    if (-not (Test-Path (Join-Path $vodka '.git'))) {
        if (Test-Path -LiteralPath $vodka) {
            Warn "Keeping the existing non-Git folder $vodka intact. Move it before installing X2Win Vodka here."
        } elseif (Ask "Download vodka's source (open source, GPL-3.0) and build X2Win Vodka (5-15 minutes)?") {
            $vodkaParent = [IO.Path]::GetFullPath((Split-Path -Parent $vodka))
            New-Item -ItemType Directory -Force -Path $vodkaParent | Out-Null
            foreach ($src in $vodkaSources) {
                $pendingVodka = Join-Path $vodkaParent ('.vodka-fetch-' + [guid]::NewGuid().ToString('N'))
                try {
                    git @noLogin clone -- $src $pendingVodka
                    if ($LASTEXITCODE -ne 0) { throw 'clone failed' }
                    git -C $pendingVodka cat-file -e "$($vodkaRecipe.base_commit)^{commit}" 2>$null
                    if ($LASTEXITCODE -ne 0) {
                        git @noLogin -C $pendingVodka fetch --quiet origin $vodkaRecipe.base_commit
                        if ($LASTEXITCODE -ne 0) { throw 'pinned commit unavailable' }
                    }
                    git -C $pendingVodka checkout --quiet --detach $vodkaRecipe.base_commit
                    if ($LASTEXITCODE -ne 0 -or (git -C $pendingVodka rev-parse HEAD) -ne $vodkaRecipe.base_commit) {
                        throw 'pinned source verification failed'
                    }
                    & (Join-Path $PSScriptRoot 'apply-engine-fixes.ps1') -EngineRoot $pendingVodka -Manifest (Join-Path $root 'engine-patches\vodka-x2win\manifest.json')
                    if (Test-Path -LiteralPath $vodka) { throw 'destination appeared during download' }
                    Move-Item -LiteralPath $pendingVodka -Destination $vodka
                    $downloadedVodka = $true
                    break
                } catch {
                    Warn "Could not obtain the tested source from ${src}: $_; trying the next place."
                } finally {
                    # Delete only the unique staging directory created by this attempt.
                    if (Test-Path -LiteralPath $pendingVodka) {
                        $resolvedPending = (Resolve-Path -LiteralPath $pendingVodka).ProviderPath
                        if ([IO.Path]::GetDirectoryName($resolvedPending) -ne $vodkaParent -or
                            [IO.Path]::GetFileName($resolvedPending) -notlike '.vodka-fetch-*') {
                            throw "Refusing cleanup outside the engine staging folder: $resolvedPending"
                        }
                        Remove-Item -LiteralPath $resolvedPending -Recurse -Force
                    }
                }
            }
            if (-not (Test-Path (Join-Path $vodka '.git'))) { Warn "Could not download vodka anywhere: the launcher plays with the other engines." }
        }
    }
    if (Test-Path (Join-Path $vodka '.git')) {
        $buildVodka = $true
        if ($downloadedVodka) {
            if ((git -C $vodka rev-parse 'HEAD^{tree}') -ne $vodkaRecipe.result_tree) {
                throw 'Fresh vodka source no longer matches the verified X2Win recipe.'
            }
        } else {
            # A checkout Setup made moves to the current recipe; one with its own changes is kept.
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'upgrade-engine.ps1') -EngineRoot $vodka -Recipe vodka-x2win
            if ($LASTEXITCODE -eq 0) { Ok "X2Win Vodka's source is on the current X2Win recipe" }
            elseif ($LASTEXITCODE -eq 2) {
                Ok "Keeping the installed X2Win Vodka source, its own changes and its build as they are."
                $buildVodka = $false
            }
            else { Warn "X2Win Vodka could not move to the new recipe: rebuilding the version it has." }
        }
        if ($buildVodka) {
            $icon = Join-Path $root 'target\x2win-icon\x2win.ico'
            & (Join-Path $PSScriptRoot 'make-icon.ps1') -Out $icon
            $env:LARP_ICON = $icon; $env:LARP_PRODUCT_NAME = 'X2Win VODKA'
            Push-Location $vodka
            try { cargo build --locked --release -p larp } finally { Pop-Location; Remove-Item Env:LARP_ICON, Env:LARP_PRODUCT_NAME -ErrorAction SilentlyContinue }
            if ($LASTEXITCODE -eq 0) { Ok "Built engines\vodka-x2win: X2Win Vodka in the launcher (Settings > Engine)" }
            else { Warn "X2Win Vodka did not build: the launcher plays with the other engines." }
        }
        $release = Join-Path $vodka 'target\release'
        if ((Test-Path (Join-Path $release 'vodka.exe')) -and -not (Test-Path (Join-Path $release 'D3D12\D3D12Core.dll'))) {
            & (Join-Path $vodka 'scripts\get-runtimes.ps1') -Components D3D12 -Destination $release
            if (Test-Path (Join-Path $release 'D3D12\D3D12Core.dll')) { Ok "X2Win Vodka's D3D12 runtime is in place" }
            else { Warn "X2Win Vodka's D3D12 runtime was not fetched: the launcher fetches it on Vodka's first start." }
        }
    }
}

# LarpCity's own builds and Vodka RDNA. On AMD (and other) cards: LarpCity's own AMD build, the
# launcher's automatic engine there (engine-patches\larpcity-amd), then Vodka RDNA, VODKA made for
# Radeon cards (engine-patches\vodka-rdna). On NVIDIA cards: LarpCity (NVIDIA), upstream LarpCity
# as it is (engine-patches\larpcity-nvidia), a choice beside X2Win Vodka. Each is upstream's source
# at the commit X2Win reviewed, downloaded by scripts\get-engine.ps1 (from X2Win's own mirror when
# upstream's link is gone); a checkout Setup made moves to a newer recipe.
$amdEngines = @(
    @{ Recipe = 'larpcity-amd'; Dir = 'engines\larpcity-amd'; Name = 'LarpCity (AMD)'; Exe = 'larp.exe'; Runtimes = @('D3D12', 'FSR'); Amd = $true
       Ask = "Download LarpCity's AMD source (open source, GPL-3.0) and build it (10-20 minutes)?" },
    @{ Recipe = 'vodka-rdna'; Dir = 'engines\vodka-rdna'; Name = 'Vodka RDNA'; Exe = 'vodka.exe'; Runtimes = @('D3D12', 'FSR'); Amd = $true
       Ask = "Download Vodka RDNA's source (VODKA for AMD cards, open source, GPL-3.0) and build it (10-20 minutes)?" },
    @{ Recipe = 'larpcity-nvidia'; Dir = 'engines\larpcity-nvidia'; Name = 'LarpCity (NVIDIA)'; Exe = 'larp.exe'; Runtimes = @(); Amd = $false
       Ask = "Also download upstream LarpCity (open source, GPL-3.0) and build it as another NVIDIA choice (10-20 minutes)?" }
) | Where-Object { $_.Amd -eq ($pc.Gpu.Vendor -ne 'nvidia') }
if ($amdEngines) {
    foreach ($amd in $amdEngines) {
        Step "$($amd.Name) (an engine in the launcher)"
        $dir = Join-Path $root $amd.Dir
        $buildAmd = $false
        if (-not (Test-Path (Join-Path $dir '.git'))) {
            if (Test-Path -LiteralPath $dir) {
                Warn "Keeping the existing non-Git folder $dir intact. Move it before installing $($amd.Name) here."
            } elseif (Ask $amd.Ask) {
                powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'get-engine.ps1') -Recipe $amd.Recipe -EngineRoot $dir
                if ($LASTEXITCODE -eq 0) { $buildAmd = $true }
                else { Warn "Could not download $($amd.Name): the launcher plays with the other engines." }
            }
        } else {
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'upgrade-engine.ps1') -EngineRoot $dir -Recipe $amd.Recipe
            if ($LASTEXITCODE -eq 0) { Ok "$($amd.Name)'s source is on the current X2Win recipe"; $buildAmd = $true }
            elseif ($LASTEXITCODE -eq 2) { Ok "Keeping the installed $($amd.Name) source, its own changes and its build as they are." }
            else { Warn "$($amd.Name) could not move to the new recipe: rebuilding the version it has."; $buildAmd = $true }
        }
        if ($buildAmd) {
            Push-Location $dir
            try { cargo build --locked --release -p larp } finally { Pop-Location }
            if ($LASTEXITCODE -eq 0) { Ok "Built $($amd.Dir): $($amd.Name) in the launcher (Settings > Engine)" }
            else { Warn "$($amd.Name) did not build: the launcher plays with the other engines." }
        }
        # Its runtime files (Microsoft's D3D12 runtime and AMD's FSR), with its own script (LarpCity's
        # source has none: X2Win's, the same files); the launcher also fetches them if missing.
        $release = Join-Path $dir 'target\release'
        if ($amd.Runtimes.Count -and (Test-Path (Join-Path $release $amd.Exe))) {
            $fetch = Join-Path $dir 'scripts\get-runtimes.ps1'
            if (-not (Test-Path -LiteralPath $fetch)) { $fetch = Join-Path $PSScriptRoot 'get-runtimes.ps1' }
            & $fetch -Components $amd.Runtimes -Destination $release
            if ((Test-Path (Join-Path $release 'D3D12\D3D12Core.dll')) -and (Test-Path (Join-Path $release 'fsr\amd_fidelityfx_loader_dx12.dll'))) { Ok "$($amd.Name)'s runtime files are in place" }
            else { Warn "$($amd.Name)'s runtime files were not fetched: the launcher fetches them on its first start." }
        }
    }
}

Step "Keeping a safety copy of the outside sources (in case a host takes them down)"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'save-sources.ps1')

Step "Translating every shader ahead of time (a few minutes)"
& (Join-Path $root 'target\diag\victory.exe') shaders $GameDir
if ($LASTEXITCODE -ne 0) { Warn "Some shaders did not translate; the game makes them as it goes." }

Step "Building the launcher"
& (Join-Path $PSScriptRoot 'build-launcher.ps1') -GameDir $GameDir
# Shortcuts made by the launcher itself, with its app id (Windows needs it to
# pin the programs to the taskbar). The older "GTA VI (X2Win)" ones go.
foreach ($place in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
    Remove-Item (Join-Path $place 'GTA VI (X2Win).lnk') -ErrorAction SilentlyContinue
}
$p = Start-Process -FilePath (Join-Path $root 'X2Win Launcher.exe') -ArgumentList '--make-shortcuts' -Wait -PassThru
if ($p.ExitCode -eq 0) { Ok "'X2Win Launcher' on the desktop; 'Grand Theft Auto VI' and 'X2Win Launcher' in the Start menu" }
else { Warn "The shortcuts were not made (code $($p.ExitCode)): start 'X2Win Launcher.exe' from this folder." }

Write-Host ""
Write-Host "  All set. Start 'X2Win Launcher' from the desktop." -ForegroundColor Green
Write-Host "  In the launcher: Settings (automatic or custom), Add to Steam, Pin & Shortcuts, Setup & Update." -ForegroundColor Green
Write-Host "  The first time in the game stutters while your graphics driver builds its pipelines." -ForegroundColor DarkGray
