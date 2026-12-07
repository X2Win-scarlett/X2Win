# Build the optional PC trainer and vehicle assistance from pinned source.
# No game is launched and nothing is installed unless -Install is supplied.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$GameExe,
    [string]$Source,
    [string]$Work = (Join-Path $env:LOCALAPPDATA 'x2win\mod-build'),
    [switch]$Install,
    [string]$ModsDir = (Join-Path $env:LOCALAPPDATA 'darner\mods'),
    [switch]$WithoutMenu
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$commit = '1328ab43e09f8193a941a4909dd22ff9f5b419ee'

# This integration is tied to the Xbox v1.0.2.1 ABI. Inspect only PE metadata;
# neither this check nor ViceHook's offline selftest executes the game.
$game = (Resolve-Path -LiteralPath $GameExe).ProviderPath
$stream = [IO.File]::OpenRead($game)
$reader = New-Object IO.BinaryReader $stream
try {
    if ($reader.ReadUInt16() -ne 0x5A4D) { throw 'The selected file is not a PE executable.' }
    $stream.Position = 0x3C; $pe = $reader.ReadUInt32()
    $stream.Position = $pe
    if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) { throw 'An x64 PE title is required.' }
    $stream.Position = $pe + 8; $stamp = $reader.ReadUInt32()
    $stream.Position = $pe + 24
    if ($reader.ReadUInt16() -ne 0x20B) { throw 'A PE32+ title is required.' }
    $stream.Position = $pe + 24 + 56; $size = $reader.ReadUInt32()
    if ($stamp -ne 1794606036 -or $size -ne 0x0B06D000) {
        throw 'This title build is unsupported by the trainer. Nothing will be installed.'
    }
} finally { $reader.Dispose(); $stream.Dispose() }

New-Item -ItemType Directory -Force -Path $Work | Out-Null
if (-not $Source) {
    $Source = Join-Path $Work ('vicehook-' + $commit.Substring(0,8))
    if (-not (Test-Path -LiteralPath $Source)) {
        $env:GIT_TERMINAL_PROMPT = '0'
        git -c credential.helper= clone --quiet --no-checkout 'https://github.com/0x000NULL/vicehook.git' $Source
        if ($LASTEXITCODE -ne 0) {
            # The repository is gone or offline: this PC's safety copy (scripts\save-sources.ps1).
            $saved = Join-Path $env:LOCALAPPDATA 'x2win\sourcesicehook.bundle'
            if (Test-Path -LiteralPath $Source) { Remove-Item -LiteralPath $Source -Recurse -Force }
            if (Test-Path -LiteralPath $saved) { git clone --quiet --no-checkout $saved $Source }
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $saved)) { throw 'ViceHook source download failed, and there is no safety copy on this PC.' }
        }
        git -C $Source checkout --quiet --detach $commit
        if ($LASTEXITCODE -ne 0) { throw 'Pinned ViceHook source is unavailable.' }
    }
}
if ((git -C $Source rev-parse HEAD) -ne $commit) { throw 'ViceHook source does not match the reviewed commit.' }
git -C $Source diff --quiet HEAD --
if ($LASTEXITCODE -ne 0) { throw 'ViceHook source has local edits; refusing to build an unreviewed variant.' }

# Generate our compatibility variant separately; never edit the supplied source.
$bridge = Join-Path $Work ('vicehook-darner-' + $commit.Substring(0,8))
if (-not (Test-Path -LiteralPath $bridge)) {
    git clone --quiet --no-hardlinks --no-checkout -- $Source $bridge
    if ($LASTEXITCODE -ne 0) { throw 'Could not stage the compatibility source.' }
    git -C $bridge checkout --quiet --detach $commit
    if ($LASTEXITCODE -ne 0) { throw 'Could not check out the reviewed source.' }
}
if ((git -C $bridge rev-parse HEAD) -ne $commit) { throw 'Unexpected compatibility source version.' }
# Start every build from the reviewed commit, so an earlier run's edits never carry over.
git -C $bridge -c core.autocrlf=false checkout --quiet --force $commit -- .
if ($LASTEXITCODE -ne 0) { throw 'Could not reset the compatibility source.' }
git -C $bridge clean -fdq
if ($LASTEXITCODE -ne 0) { throw 'Could not clean the compatibility source.' }
$core = [IO.File]::ReadAllText((Join-Path $Source 'src\core.cpp'))
$old = 'if (_wcsnicmp(name, L"victory-image-", 14) != 0) continue;'
$new = 'if (_wcsnicmp(name, L"victory-image-", 14) != 0 && _wcsnicmp(name, L"darner-image-", 13) != 0) continue;'
if ([regex]::Matches($core, [regex]::Escape($old)).Count -ne 1) { throw 'Image lookup changed; review needed.' }
$core = $core.Replace($old, $new)
$oldBuild = '    vhLog("natives bound: %zu", scanNatives());'
$newBuild = @'
    if (g_build != kKnownBuild) {
        vhLog("X2Win compatibility build: unsupported title; hook stays off");
        return 0;
    }
    vhLog("natives bound: %zu", scanNatives());
'@
if (-not $core.Contains($oldBuild)) { throw 'Build check location changed; review needed.' }
[IO.File]::WriteAllText((Join-Path $bridge 'src\core.cpp'), $core.Replace($oldBuild, $newBuild))
$cmake = [IO.File]::ReadAllText((Join-Path $Source 'CMakeLists.txt'))
if (-not $cmake.Contains('GIT_TAG v1.3.3')) { throw 'Dependency changed; review needed.' }
$cmake = $cmake.Replace('GIT_TAG v1.3.3', 'GIT_TAG 9fbd087432700d73fc571118d6a9697a36443d88')
[IO.File]::WriteAllText((Join-Path $bridge 'CMakeLists.txt'), $cmake)
# Find the game's TLS slot from the running image instead of assuming VIctory's slot 16 (Darner gets
# another slot and zeroes _tls_index; see mod-patches/vicehook-runtime-tls.txt).
$patchInfo = Get-Content -LiteralPath (Join-Path $root 'mod-patches\vicehook-runtime-tls.json') -Raw | ConvertFrom-Json
if ($patchInfo.reviewed_source_commit -ne $commit) { throw 'TLS patch was reviewed against another ViceHook commit.' }
$patchText = [IO.File]::ReadAllText((Join-Path $root 'mod-patches\vicehook-runtime-tls.txt')).Replace("`r`n", "`n")
$patchBytes = (New-Object Text.UTF8Encoding $false).GetBytes($patchText)
$sha = [Security.Cryptography.SHA256]::Create()
try { $patchHash = -join ($sha.ComputeHash($patchBytes) | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() }
if ($patchHash -ne $patchInfo.patch_sha256) { throw 'TLS patch does not match its reviewed checksum.' }
$patchFile = Join-Path $Work 'vicehook-runtime-tls.patch'
[IO.File]::WriteAllBytes($patchFile, $patchBytes)
git -C $bridge -c core.autocrlf=false apply --whitespace=nowarn $patchFile
if ($LASTEXITCODE -ne 0) { throw 'TLS patch does not apply; review needed.' }
$build = Join-Path $Work ('vicehook-darner-build-' + $commit.Substring(0,8))
cmake -S $bridge -B $build -G 'Visual Studio 17 2022' -A x64
if ($LASTEXITCODE -ne 0) { throw 'Could not configure ViceHook (Visual Studio C++ build tools are needed).' }
cmake --build $build --config Release --target ViceHook ViceMenu selftest reloadtest testplugin --parallel 2
if ($LASTEXITCODE -ne 0) { throw 'ViceHook compilation failed.' }
$release = Join-Path $build 'Release'
& (Join-Path $release 'selftest.exe') $game
if ($LASTEXITCODE -ne 0) { throw 'Offline native scan failed. Nothing will be installed.' }
& (Join-Path $release 'reloadtest.exe') (Join-Path $release 'testplugin.asi')
if ($LASTEXITCODE -ne 0) { throw 'Plugin loading test failed. Nothing will be installed.' }

$previousSdk = $env:VICEHOOK_SDK_DIR
$previousLib = $env:VICEHOOK_LIB_DIR
try {
    $env:VICEHOOK_SDK_DIR = Join-Path $Source 'sdk\inc'
    $env:VICEHOOK_LIB_DIR = $release
    $manifest = Join-Path $root 'mods\x2win-assist\Cargo.toml'
    cargo test --locked --manifest-path $manifest
    if ($LASTEXITCODE -ne 0) { throw 'Vehicle assistance policy tests failed.' }
    cargo build --locked --release --features plugin --manifest-path $manifest
    if ($LASTEXITCODE -ne 0) { throw 'Vehicle assistance compilation failed.' }
} finally { $env:VICEHOOK_SDK_DIR = $previousSdk; $env:VICEHOOK_LIB_DIR = $previousLib }

$plugin = Join-Path $root 'mods\x2win-assist\target\release\x2win_assist.dll'
Write-Host "Built: $plugin"
if (-not $Install) {
    Write-Host 'Build and offline checks complete. Nothing installed; no game launched.'
    return
}
if (Get-Process darner,victory -ErrorAction SilentlyContinue) {
    throw 'A game runtime is open. The build is ready; installation waits until it is closed.'
}
New-Item -ItemType Directory -Force -Path $ModsDir | Out-Null
$files = @(
    @{ Source=(Join-Path $release 'ViceHook.dll'); Name='ViceHook.dll' },
    @{ Source=$plugin; Name='X2WinAssist.asi' }
)
if (-not $WithoutMenu) { $files += @{ Source=(Join-Path $release 'ViceMenu.asi'); Name='ViceMenu.asi' } }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
foreach ($file in $files) {
    $dest = Join-Path $ModsDir $file.Name
    if (Test-Path -LiteralPath $dest) { Copy-Item -LiteralPath $dest -Destination ($dest + '.before-' + $stamp) }
    Copy-Item -LiteralPath $file.Source -Destination $dest -Force
}
foreach ($notice in @('LICENSE','NOTICE.md')) {
    Copy-Item -LiteralPath (Join-Path $Source $notice) -Destination (Join-Path $ModsDir ('ViceHook-' + $notice)) -Force
}
Copy-Item -LiteralPath (Join-Path $Source 'data\LICENSE-nativedb') -Destination (Join-Path $ModsDir 'ViceHook-LICENSE-nativedb') -Force
Copy-Item -LiteralPath (Join-Path $build '_deps\minhook-src\LICENSE.txt') -Destination (Join-Path $ModsDir 'MinHook-LICENSE.txt') -Force
[IO.File]::WriteAllText((Join-Path $ModsDir 'X2Win-compatibility.txt'), "ViceHook $commit; X2Win adds darner-image lookup, finds the game's TLS slot at run time, and refuses unknown game builds. MinHook pinned to 9fbd087432700d73fc571118d6a9697a36443d88. Source and rebuild instructions: mods/x2win-assist/README.md in X2Win.")
Write-Host "Installed optional story-mode mods in $ModsDir. F4 opens ViceMenu; F10 toggles experimental engine assistance."
Write-Host 'Engine assistance starts OFF. Set X2WIN_AUTO_ENGINE=1 before launching to opt in; hotwire completion is not verified.'
