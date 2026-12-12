# X2Win installer: the one line in the guide downloads this and runs it.
#
#   irm https://raw.githubusercontent.com/X2Win-scarlett/X2Win/main/scripts/install.ps1 | iex
#
# Installs Git if it is missing (asked first), downloads X2Win into a folder you confirm, and
# starts the setup (scripts\setup.ps1), which does the rest. Run it again later and it finds the
# folder and starts the setup again. Nothing of the game is downloaded: you supply it.
# For testing: X2WIN_DIR names the folder without asking; X2WIN_NO_SETUP=1 stops before the setup.
& {
    $ErrorActionPreference = 'Stop'
    $repo = 'https://github.com/X2Win-scarlett/X2Win'
    function Say($text, $color = 'Gray') { Write-Host "   $text" -ForegroundColor $color }
    function Ask($text) { (Read-Host "   $text [Y/n] (Enter = yes)") -notmatch '^[nN]' }
    function Refresh-Path {
        $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
        # Git's own installer puts this on the PATH, but a window opened before it does not see it.
        foreach ($git in "$env:ProgramFiles\Git\cmd", "$env:LOCALAPPDATA\Programs\Git\cmd") {
            if (Test-Path -LiteralPath (Join-Path $git 'git.exe')) { $env:Path += ";$git" }
        }
    }
    function Is-X2Win($dir) {
        if (-not (Test-Path -LiteralPath (Join-Path $dir '.git'))) { return $false }
        # Windows PowerShell 5.1 makes a native program's error text a stopping error under 'Stop'.
        $ErrorActionPreference = 'Continue'
        $origin = git -C $dir remote get-url origin 2>$null
        return [bool]($origin -match 'X2Win')
    }

    Write-Host ''
    Write-Host '  X2WIN INSTALLER  -  GTA VI (Xbox Series version) on PC' -ForegroundColor Magenta
    Write-Host '  You need your own copy of the game. Not affiliated with Rockstar Games.' -ForegroundColor DarkGray
    Write-Host ''
    if (-not [Environment]::Is64BitOperatingSystem) { Say '64-bit Windows is needed. X2Win cannot run on this PC.' Red; return }

    # 1. Git, which downloads X2Win and keeps it up to date.
    Refresh-Path
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Say 'Git is needed to download X2Win, and it is not on this PC yet.' Yellow
        if ((Get-Command winget -ErrorAction SilentlyContinue) -and (Ask 'Install Git now?')) {
            winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
            Refresh-Path
        }
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            Say 'Git is still missing. Install it from https://git-scm.com/download/win' Red
            Say '(click "Click here to download", run it, and keep every option as it is),' Red
            Say 'then close this window, open PowerShell again and paste the same line.' Red
            return
        }
    }
    Say 'Git found.' Green

    # 2. The folder X2Win goes in: one found from an earlier run, or one on the fixed drive with the most room.
    $dir = $env:X2WIN_DIR
    $drives = [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | Sort-Object AvailableFreeSpace -Descending
    if (-not $dir) {
        $dir = $drives | ForEach-Object { Join-Path $_.RootDirectory.FullName 'X2Win' } | Where-Object { Is-X2Win $_ } | Select-Object -First 1
        if ($dir) { Say "X2Win is already in $dir : starting its setup again." Green }
    }
    while (-not $dir) {
        $suggested = Join-Path $drives[0].RootDirectory.FullName 'X2Win'
        Write-Host ''
        Say "X2Win will go in $suggested (it needs about 30 GB)."
        $answer = "$(Read-Host '   Press Enter to use that folder, or type another folder and press Enter')".Trim().Trim('"')
        $candidate = if ($answer) { $answer } else { $suggested }
        if (-not [IO.Path]::IsPathRooted($candidate)) { Say 'Type a whole folder, like D:\X2Win.' Yellow; continue }
        if ((Test-Path -LiteralPath $candidate) -and -not (Is-X2Win $candidate) -and (Get-ChildItem -LiteralPath $candidate -Force | Select-Object -First 1)) {
            Say "$candidate already has other files in it. Pick an empty or new folder." Yellow; continue
        }
        $dir = $candidate
    }
    $free = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($dir)).AvailableFreeSpace
    if ($free -lt 30GB) { Say ("Only {0:N0} GB free on that drive: X2Win needs about 30 GB. It may run out of room." -f ($free / 1GB)) Yellow }

    # 3. Download it (or keep the copy that is there: the setup brings it up to date).
    if (-not (Is-X2Win $dir)) {
        Write-Host ''
        Say "Downloading X2Win into $dir ..."
        git clone $repo $dir
        if ($LASTEXITCODE -ne 0 -or -not (Is-X2Win $dir)) {
            Say 'The download did not finish. Check your internet connection and paste the same line again.' Red
            return
        }
    }
    Say "X2Win is in $dir" Green

    # 4. The setup does the rest: build tools, your game folder, building, the launcher on the desktop.
    if ($env:X2WIN_NO_SETUP -eq '1') { Say 'X2WIN_NO_SETUP=1: not starting the setup.' Yellow; return }
    Write-Host ''
    Say 'Starting the setup. It asks a few questions ending in [Y/n]: press Enter for yes.' Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'scripts\setup.ps1')
    Write-Host ''
    if ($LASTEXITCODE -ne 0) {
        Say 'The setup stopped (see the red text above).' Yellow
        Say "To try again, open the folder $dir and double-click 'Setup X2Win'." Yellow
    } else {
        Say "Done. If you ever need the setup again, open $dir and double-click 'Setup X2Win'." Green
    }
}
