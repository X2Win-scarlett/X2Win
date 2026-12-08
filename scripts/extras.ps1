# The launcher's EXTRAS: other people's mods (extras\extras.json), fetched at a pinned commit and
# built here from source. Run hidden by the launcher, which shows its progress.
#
#   powershell -ExecutionPolicy Bypass -File scripts\extras.ps1 -Id menyoo -Action install
#
# Actions (every extra works the same way):
#   install  fetch the source (or its kept copy) and build it, then switch it on
#   on       switch it on: injector  starts beside the game (the launcher starts it at PLAY)
#                          dxgi      dxgi.dll and its folder beside each engine's program
#                          patcher   the mod's own script edits packs.rpf (keeping the original bytes)
#   off      switch it off: the same undone; what was built stays, so ON is quick
#   remove   off, then the build is deleted (the kept source copy stays)
#   status   one "@state <id> <none|off|on|nogame|page>" line per extra
#
# Lines for the launcher: "@step", "@note", "@done", "@fail", "@state" (see update.ps1).
param(
    [string]$Id = '',
    [ValidateSet('install', 'on', 'off', 'remove', 'status')][string]$Action = 'status'
)
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
function Say([string]$kind, [string]$text) { Write-Host "@$kind $text" }
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$noLogin = @('-c', 'credential.helper=', '-c', 'credential.interactive=never')
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User') + ";$env:USERPROFILE\.cargo\bin"

$list = @((Get-Content -Raw (Join-Path $root 'extras\extras.json') | ConvertFrom-Json).extras)
# Builds go on C: (with the kept sources), not beside X2Win: they are large.
$base = Join-Path $env:LOCALAPPDATA 'x2win\extras'
$kept = Join-Path $env:LOCALAPPDATA 'x2win\sources'

# Each engine's program folder: the dxgi menus go beside them.
function Get-EngineDirs([string[]]$engines) {
    $dirs = @()
    if ($engines -contains 'amd') { foreach ($b in 'diag', 'release') { $d = Join-Path $root "target\$b"; if (Test-Path (Join-Path $d 'victory.exe')) { $dirs += $d } } }
    # X2Win (NVIDIA): X2Win's CNF/LarpCity, larp.exe in engines\cnf (it loads a dxgi.dll beside it as Darner does).
    if ($engines -contains 'nvidia') { $d = Join-Path $root 'engines\cnf\target\release'; if (Test-Path (Join-Path $d 'larp.exe')) { $dirs += $d } }
    # Darner (old).
    if ($engines -contains 'darner') { foreach ($b in 'release', 'diag') { $d = Join-Path $root "engines\darner\target\$b"; if (Test-Path (Join-Path $d 'darner.exe')) { $dirs += $d } } }
    $dirs
}

# The game folder (the one with packs.rpf), from the launcher's settings or victory.toml.
function Get-GameDir {
    $ini = Join-Path $root 'launcher.ini'
    if (Test-Path $ini) {
        $line = Get-Content $ini | Where-Object { $_ -match '^\s*GameExe\s*=' } | Select-Object -First 1
        if ($line -match '=\s*(.+)$') { $exe = $Matches[1].Trim().Trim('"').Trim("'"); if (Test-Path -LiteralPath $exe) { return Split-Path $exe } }
    }
    $toml = Join-Path $root 'victory.toml'
    if (Test-Path $toml) {
        $line = Get-Content $toml | Where-Object { $_ -match '^\s*game_dir\s*=' } | Select-Object -First 1
        if ($line -match "=\s*['""](.+)['""]") { return $Matches[1] }
    }
    $null
}

function Find-Python {
    foreach ($c in 'python', 'py') {
        $p = (Get-Command $c -ErrorAction SilentlyContinue).Source
        if ($p -and $p -notmatch 'WindowsApps') { return $p }
    }
    $null
}

# A source at its pinned commit in $dir: from the repository (or its mirrors), else the kept copy.
# A copy is kept after, so it still builds if the repository is taken down.
function Get-Source([string]$url, [string[]]$mirrors, [string]$commit, [string]$dir, [string]$name) {
    $bundle = Join-Path $kept "extra-$name.bundle"
    if (-not (Test-Path (Join-Path $dir '.git'))) {
        New-Item -ItemType Directory -Force $dir | Out-Null
        git -C $dir init --quiet 2>&1 | Out-Null
    }
    $have = { git -C $dir cat-file -e "$commit^{commit}" 2>$null; $LASTEXITCODE -eq 0 }
    if (-not (& $have)) {
        $from = @($url) + @($mirrors | Where-Object { $_ })
        if (Test-Path $bundle) { $from += $bundle }
        foreach ($f in $from) {
            git -C $dir @noLogin fetch --quiet $f '+refs/heads/*:refs/remotes/source/*' 2>&1 | ForEach-Object { "$_" }
            if (& $have) { break }
        }
    }
    if (-not (& $have)) { throw "Could not get $name's source at its pinned version (offline, or the repository is gone and no copy is kept)." }
    git -C $dir -c advice.detachedHead=false checkout --quiet --force $commit 2>&1 | ForEach-Object { "$_" }
    git -C $dir clean -fdq -e target -e build 2>&1 | Out-Null
    New-Item -ItemType Directory -Force $kept | Out-Null
    git -C $dir update-ref refs/x2win/pinned $commit
    $tmp = "$bundle.new"
    git -C $dir bundle create --quiet $tmp --all 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0 -and (Test-Path $tmp)) { Move-Item -Force $tmp $bundle } else { Remove-Item $tmp -ErrorAction SilentlyContinue }
}

function Invoke-CargoBuild([string]$dir, [string[]]$more) {
    Push-Location $dir
    try { cargo.exe build --release -j 6 @more 2>&1 | ForEach-Object { "$_" } } finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw 'It did not build (cargo): the log has the compiler''s words.' }
}

# What a dxgi menu's built files are, and where its switched-off copies wait.
function Get-DxgiFiles($x, [string]$d) {
    @{ dll = Join-Path $d 'dxgi.dll'; off = Join-Path $d "dxgi.dll.x2win-$($x.id)"; stuff = Join-Path $d $x.stuff; mark = Join-Path $d "$($x.stuff)\x2win-extra.txt" }
}

function Test-Built($x) {
    $dir = Join-Path $base $x.id
    switch ($x.kind) {
        'injector' { Test-Path (Join-Path $dir 'program.txt') }
        'dxgi' { Test-Path (Join-Path $dir 'dxgi.dll') }
        'patcher' { Test-Path (Join-Path $dir "src\$($x.script)") }
        default { $false }
    }
}

function Get-State($x) {
    $dir = Join-Path $base $x.id
    if ($x.kind -eq 'page') { return 'page' }
    if ($x.kind -eq 'patcher') {
        $game = Get-GameDir
        if (-not $game -or -not (Test-Path (Join-Path $game 'packs.rpf'))) { return 'nogame' }
    }
    if (-not (Test-Built $x)) { return 'none' }
    switch ($x.kind) {
        'injector' { if (Test-Path (Join-Path $dir 'on.txt')) { 'on' } else { 'off' } }
        'dxgi' {
            $on = @(Get-EngineDirs $x.engines | Where-Object { $f = Get-DxgiFiles $x $_; (Test-Path $f.dll) -and (Test-Path $f.mark) -and (Get-Content $f.mark -ErrorAction SilentlyContinue) -match "^$($x.id)\b" })
            if ($on.Count) { 'on' } else { 'off' }
        }
        'patcher' {
            # The mod's own record: it keeps the original bytes in the game folder while it is applied.
            $py = Find-Python
            if (-not $py) { return 'off' }
            $out = & $py -I (Join-Path $dir "src\$($x.script)") status (Get-GameDir) 2>&1 | ForEach-Object { "$_" }
            # Lucia's lists "patched <part>" lines; Mandy's says "Mandy   : installed (...)".
            $patched = @($out | Where-Object { $_ -match '^\s*patched\b' -or $_ -match ':\s*installed\b' }).Count
            if ($patched) { 'on' } else { 'off' }
        }
    }
}

function Enable-Extra($x) {
    $dir = Join-Path $base $x.id
    foreach ($c in @($x.conflicts | Where-Object { $_ })) {
        $other = $list | Where-Object { $_.id -eq $c }
        if ($other -and (Get-State $other) -eq 'on') {
            Say note "$($other.name) is switched off (only one of them at a time)."
            Disable-Extra $other
        }
    }
    switch ($x.kind) {
        'injector' { Set-Content (Join-Path $dir 'on.txt') 'on' }
        'dxgi' {
            $targets = @(Get-EngineDirs $x.engines)
            if (-not $targets.Count) { throw 'No engine is built here yet: run Setup first.' }
            foreach ($d in $targets) {
                $f = Get-DxgiFiles $x $d
                if ((Test-Path $f.dll) -and -not ((Test-Path $f.mark) -and (Get-Content $f.mark) -match "^$($x.id)\b")) {
                    $mine = @($list | Where-Object { $_.kind -eq 'dxgi' -and (Test-Path (Join-Path $d "$($_.stuff)\x2win-extra.txt")) })
                    if (-not $mine.Count) { throw "$d already has a dxgi.dll that X2Win did not put there: take it away first." }
                }
                New-Item -ItemType Directory -Force $f.stuff | Out-Null
                Copy-Item -Force (Join-Path $dir 'dxgi.dll') $f.dll
                Remove-Item $f.off -ErrorAction SilentlyContinue
                # Its settings, names and scripts: put there once, then kept (you may have changed them).
                $src = Join-Path $dir 'src'
                $cfg = Join-Path $src "config\$($x.config).example.ini"
                if ((Test-Path $cfg) -and -not (Test-Path (Join-Path $f.stuff "$($x.config).ini"))) { Copy-Item $cfg (Join-Path $f.stuff "$($x.config).ini") }
                foreach ($n in 'rvas', 'names') {
                    $from = Join-Path $src "config\$n.example.json"
                    if ((Test-Path $from) -and -not (Test-Path (Join-Path $f.stuff "$n.json"))) { Copy-Item $from (Join-Path $f.stuff "$n.json") }
                }
                foreach ($sub in 'config\languages', 'config\scripts', 'assets\Previews') {
                    $from = Join-Path $src $sub
                    if ((Test-Path $from) -and -not (Test-Path (Join-Path $f.stuff (Split-Path -Leaf $sub)))) { Copy-Item -Recurse $from $f.stuff }
                }
                Set-Content $f.mark "$($x.id) $($x.commit)"
            }
        }
        'patcher' {
            $gd = Get-GameDir
            $py = Find-Python
            if (-not $py) { throw 'Python 3 is needed (python.org, with "Add to PATH" ticked).' }
            if ($x.id -eq 'mandy-nude' -and -not ((Test-Path "$env:ProgramFiles\7-Zip\7z.exe") -or (Test-Path "${env:ProgramFiles(x86)}\7-Zip\7z.exe") -or (Get-Command 7z -ErrorAction SilentlyContinue))) {
                throw '7-Zip is needed for this one (7-zip.org).'
            }
            Say note 'Hard-linked copies of the game change together with it.'
            & $py -I (Join-Path $dir "src\$($x.script)") install $gd --yes 2>&1 | ForEach-Object { "$_" }
            if ($LASTEXITCODE -ne 0) {
                & $py -I (Join-Path $dir "src\$($x.script)") uninstall $gd --yes 2>&1 | ForEach-Object { "$_" }
                throw "$($x.name) does not fit this copy of the game (a different version?), so it was not applied: see the log."
            }
        }
    }
}

function Disable-Extra($x) {
    $dir = Join-Path $base $x.id
    switch ($x.kind) {
        'injector' { Remove-Item (Join-Path $dir 'on.txt') -ErrorAction SilentlyContinue }
        'dxgi' {
            foreach ($d in Get-EngineDirs @('amd', 'nvidia', 'darner')) {
                $f = Get-DxgiFiles $x $d
                if ((Test-Path $f.mark) -and (Get-Content $f.mark) -match "^$($x.id)\b" -and (Test-Path $f.dll)) {
                    Move-Item -Force $f.dll $f.off
                }
            }
        }
        'patcher' {
            $gd = Get-GameDir
            $py = Find-Python
            if (-not $gd) { throw 'The game folder is not known: choose the game in Settings.' }
            if (-not $py) { throw 'Python 3 is needed to put the original bytes back.' }
            & $py -I (Join-Path $dir "src\$($x.script)") uninstall $gd --yes 2>&1 | ForEach-Object { "$_" }
            if ($LASTEXITCODE -ne 0) { throw "$($x.name) could not put every original byte back: see the log." }
        }
    }
}

function Build-Extra($x) {
    $dir = Join-Path $base $x.id
    $src = Join-Path $dir 'src'
    Say step "Getting $($x.name)'s source"
    Get-Source $x.source @($x.mirrors) $x.commit $src $x.id
    switch ($x.kind) {
        'injector' {
            if ($x.id -like 'zrox*') {
                if ($x.overlay) {
                    Say step 'Adding the v2 changes'
                    $ov = Join-Path $dir 'overlay'
                    Get-Source $x.overlay.source @() $x.overlay.commit $ov "$($x.id)-overlay"
                    Copy-Item -Recurse -Force (Join-Path $ov 'overlay\*') $src
                }
                Say step "Building $($x.name) (a few minutes)"
                foreach ($m in 'mods\examples\trainer', 'mods\hotload', 'mods\examples\kbm') { Invoke-CargoBuild (Join-Path $src $m) @() }
                Invoke-CargoBuild $src @('-p', 'zrox-patch', '-p', 'zrox-inject')
                $exe = Join-Path $src 'target\release\Z-ROX.exe'
            } elseif ($x.id -eq 'vicex') {
                Say step 'Building ViceX (a few minutes)'
                Push-Location $src
                try {
                    cmake -B build -A x64 2>&1 | ForEach-Object { "$_" }
                    if ($LASTEXITCODE -ne 0) { throw 'CMake could not set up the build (Visual Studio 2022 with C++, and CMake, are needed).' }
                    cmake --build build --config Release --target vicex_launcher -j 6 2>&1 | ForEach-Object { "$_" }
                    if ($LASTEXITCODE -ne 0) { throw 'ViceX did not build: the log has the compiler''s words.' }
                } finally { Pop-Location }
                $exe = Join-Path $src 'build\Release\ViceX.exe'
            }
            if (-not (Test-Path $exe)) { throw "The build finished but $exe is not there." }
            Set-Content (Join-Path $dir 'program.txt') $exe
        }
        'dxgi' {
            Say step "Building $($x.name) (a few minutes)"
            Invoke-CargoBuild $src @()
            $dll = Join-Path $src 'target\release\dxgi.dll'
            if (-not (Test-Path $dll)) { throw 'The build finished but dxgi.dll is not there.' }
            Copy-Item -Force $dll (Join-Path $dir 'dxgi.dll')
        }
        'patcher' {
            $gd = Get-GameDir
            if (-not $gd -or -not (Test-Path (Join-Path $gd 'packs.rpf'))) { throw 'The game folder (with packs.rpf) is not known: choose the game in Settings.' }
        }
    }
}

try {
    if ($Action -eq 'status') {
        foreach ($x in $list) { Say state "$($x.id) $(Get-State $x)" }
        Say done 'Checked.'
        exit 0
    }
    $x = $list | Where-Object { $_.id -eq $Id } | Select-Object -First 1
    if (-not $x) { throw "There is no extra named '$Id'." }
    if ($x.kind -eq 'page') { throw "$($x.name) is a page to open, not something to install." }
    if (@(Get-Process victory, darner, larp -ErrorAction SilentlyContinue).Count) { throw 'The game is running: close it first.' }
    switch ($Action) {
        'install' {
            Build-Extra $x
            Say step "Switching $($x.name) on"
            Enable-Extra $x
            if ($x.kind -eq 'dxgi') { Say note 'Built from source, its table of game addresses (rvas.json) is empty: the menu opens, but its trainer options need a filled-in rvas.json in its folder.' }
            Say done "$($x.name) is installed and on."
        }
        'on' {
            if (-not (Test-Built $x)) { Build-Extra $x }
            Say step "Switching $($x.name) on"
            Enable-Extra $x
            Say done "$($x.name) is on."
        }
        'off' {
            Say step "Switching $($x.name) off"
            Disable-Extra $x
            Say done "$($x.name) is off."
        }
        'remove' {
            Say step "Removing $($x.name)"
            if ((Get-State $x) -eq 'on') { Disable-Extra $x }
            if ($x.kind -eq 'dxgi') {
                foreach ($d in Get-EngineDirs @('amd', 'nvidia', 'darner')) {
                    $f = Get-DxgiFiles $x $d
                    if ((Test-Path $f.mark) -and (Get-Content $f.mark) -match "^$($x.id)\b") {
                        Remove-Item $f.off -ErrorAction SilentlyContinue
                        Remove-Item $f.mark -ErrorAction SilentlyContinue
                        Say note "Its settings stay in $($f.stuff)."
                    }
                }
            }
            # The build goes; the kept copy of its source (in x2win\sources) stays.
            Remove-Item -Recurse -Force (Join-Path $base $x.id) -ErrorAction SilentlyContinue
            Say done "$($x.name) is removed."
        }
    }
} catch {
    Say fail "$($_.Exception.Message)"
    exit 1
}
