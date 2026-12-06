# X2Win Assist (experimental)

A Rust plugin for [ViceHook](https://github.com/0x000NULL/vicehook), built
against reviewed commit `1328ab43e09f8193a941a4909dd22ff9f5b419ee`.
Story mode, Xbox Series v1.0.2.1 only. No game content is included.
The build recipe adds recognition of Darner's renamed `darner-image-*`
modules, refuses unknown title timestamps before hooking, and pins MinHook
to commit `9fbd087432700d73fc571118d6a9697a36443d88` (v1.3.3).
It also applies `mod-patches/vicehook-runtime-tls.txt`: ViceHook finds the
game's thread-local block from the slot the runtime actually uses (read from
Darner's rewritten `gs:[0x58]` loads, since Darner sets `_tls_index` to 0),
instead of VIctory's fixed slot 16. Checked offline only so far.
These changes are generated in a separate build source tree; the original
review checkout stays intact.

This is a **vehicle engine assistance experiment**, not a complete Leonida
port or a verified hotwiring bypass. Engine start is an available game native;
whether it also completes the title's hotwiring interaction needs an in-game
test. Do not label that interaction fixed based on compilation or unit tests.

Build from the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build-assist.ps1 -GameExe 'D:\your-game\game_scarlett_master.exe'
```

Needs Rust, Git, CMake and Visual Studio 2022 C++ build tools. Dependencies
are built from pinned source outside this repository under
`%LOCALAPPDATA%\x2win\mod-build`. Offline checks map the user's executable
without running it and verify the native scan; the loading test uses a dummy
plugin. The command does not launch a game or install mods.

Add `-Install` to install into Darner's mods folder while the game is closed.
`-ModsDir <folder>` supports an isolated test profile. `-WithoutMenu` leaves
ViceMenu out. Existing same-name files are backed up. This does not touch
other mods, saved games or game archives. To remove it, delete
`X2WinAssist.asi`; remove `ViceMenu.asi` and `ViceHook.dll` only if nothing
else uses them. Other installed hook systems can conflict; test separately.

- **F4**: ViceMenu's existing player, weapons, vehicle, teleport and world
  features, preserving its upstream functionality.
- **F10**: toggle this plugin's engine assist (starts off).
- `X2WIN_AUTO_ENGINE=1`: explicitly enable assistance at startup.

The assist waits until the local character has occupied the actual driver's
seat for at least 750 ms. It acts only on a stationary stolen vehicle with a
healthy engine, once per continuous occupancy. Passengers, entering/dead
players, moving vehicles and wrecks are left alone. It neither accelerates
nor repeatedly forces an engine on, so manual controls remain available.
Missing natives or an unsupported game build disable the plugin. The check
does not establish that every native's inferred meaning is correct.

## Attribution

X2Win Assist's own code is GPL-3.0-or-later (repository LICENSE). ViceHook is
MIT, copyright 2026 Ethan Aldrich; MinHook is BSD-2-Clause. Their notices ship
with the optional installation. Native identifiers are generated at build
time from ViceHook's SDK, adapted from ScriptHook VI's NativeDB at commit
`505c54a`, licensed CC BY 4.0. See ViceHook's NOTICE.md and
data/LICENSE-nativedb. Our plugin changes the language and selects a subset;
it does not redistribute a game executable or native code.
