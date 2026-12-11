# Plays the game on CNF/LarpCity v1.2.5 (built from source in engines\cnf) with your X2Win play settings.
# Its saves are a COPY in engines\cnf-data (made 2026-12-08), so progress here stays separate from X2Win's.
$cnf = 'D:\Torrent Downloads\X2Win-Tutorial\engines\cnf\target\release\larp.exe'
$game = 'D:\Torrent Downloads\scarletgame\game_scarlett_master.exe'
Get-ChildItem env: | Where-Object Name -like 'LARP_*' | ForEach-Object { Remove-Item "env:$($_.Name)" }
$env:LARP_DATA_DIR = 'D:\Torrent Downloads\X2Win-Tutorial\engines\cnf-data'
$env:LARP_CACHE_DIR = Join-Path $env:LOCALAPPDATA 'larp-bench\cache'   # the shaders the test already built
$env:LARP_DLSS_PATH = 'D:\Torrent Downloads\X2Win-Tutorial\engines\darner\nvidia-sdk\Streamline\bin\x64'
$env:LARP_RESOLUTION = '1080p'
$env:LARP_UPSCALER = 'dlss'
$env:LARP_UPSCALER_SCALE = 'performance'
$env:LARP_FRAME_GENERATION = '4x'
$env:LARP_FRAME_RATE = '60'
$env:LARP_TEXTURE_DETAIL = '2'
$env:LARP_SHARPENING = 'off'
$env:LARP_CONTROLS = 'mnk'
$env:LARP_SKIP_BINK = '1'
& $cnf run "$game" --execute --console series-s
