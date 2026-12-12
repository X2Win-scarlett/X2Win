<p align="center"><img src="docs/images/x2win-logo.png" alt="X2Win" width="300"></p>

# X2Win: GTA VI (Xbox Series version) on PC

X2Win runs **your own copy** of GTA VI's Xbox Series version on Windows, with a
launcher that picks the right emulator and settings for your PC, adds the game to
Steam and pins it to your taskbar. You need your own copy of the game, from your
own console: this repository contains no game files, and none are shared.

**[Step-by-step guide: from nothing to playing, in your Steam library](docs/X2WIN-GUIDE.md)**

[![Setup tutorial video (3:48): click to watch](docs/images/tutorial-thumb.jpg)](https://drive.proton.me/urls/HS0GJK138R#9Y2b9DNey5Qh)

*Setup tutorial video (3:48, opens on Proton Drive).*

**Install:** press the **Windows key**, type `powershell`, press **Enter**. In the
window that opens, paste this line (right-click pastes) and press **Enter**:

```powershell
irm https://raw.githubusercontent.com/X2Win-scarlett/X2Win/main/scripts/install.ps1 | iex
```

It installs Git if needed, downloads X2Win (into `D:\X2Win` or the drive with
the most room; it asks first) and runs the setup. The setup checks your PC (and
offers to install Rust and the C++ build tools: press **Enter** for yes), asks
for your game folder, builds everything, translates the shaders and puts
**X2Win Launcher** on your desktop. To run the setup again later, double-click
**Setup X2Win** in the X2Win folder. The [guide](docs/X2WIN-GUIDE.md) has every
step in detail.

## The launcher

![The X2Win Launcher's home screen](docs/images/launcher-home.png)

- **PLAY** starts the game with the engine and settings for your PC. The panel at
  the bottom shows what was detected (graphics card, RAM) and which engine plays.
- **Play GTA VI.exe**, built beside it, starts the game straight away with the
  saved settings, without the menu: for Steam, the taskbar or a desktop shortcut.
- **SETUP & UPDATE** gets the newest version and rebuilds; **OPEN LOGS** opens the
  log folder when something goes wrong.
- Opening the launcher plays the X2Win logo animation with its sound; closing it
  plays the same animation backwards (`Intro=0` in launcher.ini leaves both out).

<img src="docs/images/launcher-loading.png" alt="The loading window shown while the game starts" width="440">

- While the game starts, a small loading window shows the logo, a spinner and a
  progress bar, and closes once the game's own window is up. The launcher waits
  minimized and comes back when the game ends.

### Engines, picked for your graphics card

![Settings: mode and engine](docs/images/launcher-settings.png)

- **NVIDIA cards (since 2026-12-11): X2Win Vodka** where Setup has built it,
  X2Win's fork of [skuza-oss/vodka](https://github.com/skuza-oss/vodka) (a LarpCity
  fork, GPL-3.0; `engines\vodka-x2win`). On the same save and settings (ray tracing
  on and off, no frame generation, the CPU at 2 GHz) it made 26 to 27 FPS with a
  1 % low of 21.5, against X2Win CNF's 17 to 18 and 12 to 13.6, with no pauses. Its
  first start compiles the game's pipelines (long once: they are kept). Otherwise
  **X2Win CNF**, X2Win's fork of
  **CNF/LarpCity** v1.2.5 (github.com/larpcity/larp, GPL-3.0; its branch `x2win`
  in `engines\cnf`). On the same settings and spot (Series S, 1080p, DLSS
  performance, 4x frame generation) it was smooth in 3 runs of 3 (0.2 to 0.6
  hitches a minute, 24 to 27 FPS), where X2Win (NVIDIA) stuttered in about half
  of its runs. X2Win adds its name, icon and colours and Darner's hold-to-sprint
  and look keys; the launcher starts its `larp.exe` with your DLSS and frame
  generation choices, writes its `controls.ini` from your X2Win controls and plays
  your own saves. In the game, F10 opens its menu. Its ray tracing off switch
  makes rooms render nearly black for now, so the launcher keeps ray tracing on.
- **X2Win (NVIDIA):** X2Win's fork of [Darner](https://git.gtahub.st/TrustNo1/Darner)
  by TrustNo1 (trustno1-coder), the continuation of VIctory-NVIDIA: DLSS,
  frame generation (2x to 6x on RTX 40 and 50 cards), mouse and keyboard and its
  own in-game F1 menu are its work. X2Win adds the launcher and a
  [reproducible source fix recipe](engine-patches/darner/README.md) for input,
  shader-cache allocation, streaming invalidation and benchmark reliability.
  Setup builds it into `engines\darner`; Settings > Engine offers it, the
  launcher gets NVIDIA's DLSS files in one click, sets frame generation, writes
  its keys from the launcher's Controls page, and shares your saves with the
  other engines.
- **AMD cards (since 2026-12-12): LarpCity (AMD)**, LarpCity's own AMD build (branch
  `release/amd-v1.3.1`; `engines\larpcity-amd`), where Setup has built it, also on cards
  that are neither NVIDIA nor AMD. Otherwise **Vodka RDNA**, VODKA made to run on Radeon
  cards ([VGLALALA/vodka-rdna](https://github.com/VGLALALA/vodka-rdna), GPL-3.0;
  `engines\vodka-rdna`). Both are upstream's source
  at the commit X2Win reviewed, with no changes of ours
  ([engine-patches\vodka-rdna](engine-patches/vodka-rdna/README.md),
  [engine-patches\larpcity-amd](engine-patches/larpcity-amd/README.md)). Vodka RDNA's
  replacement shaders come from VODKA v0.5.5's own source and its build compiles them;
  its first start fetches Microsoft's D3D12 runtime and AMD's FSR files. On a PC that
  updates from an older X2Win, the update downloads and builds LarpCity (AMD).
- **LarpCity (NVIDIA):** upstream LarpCity as it is (branch `main`;
  `engines\larpcity-nvidia`, [engine-patches\larpcity-nvidia](engine-patches/larpcity-nvidia/README.md)),
  another NVIDIA choice in Settings > Engine; Setup offers it on NVIDIA PCs.
- **X2Win (AMD, old):** X2Win's first engine:
  [Belobug's AMD version](https://github.com/Belobug/VIctory-Belobug-AMD),
  heavily changed (see [What X2Win changes in its engine](#what-x2win-changes-in-its-engine)).
  It plays only when chosen, or when no other engine is built.
- **Settings > Engine** chooses one yourself. Where the old VIctory-NVIDIA is still
  built in `engines\victory-nvidia`, it is offered there too; it was taken down,
  so setup cannot download it any more.
- All engines use the same saves, and the saves are copied aside each time the
  engine changes.

### Settings

![Settings: the NVIDIA engine, game and picture](docs/images/launcher-settings-more.png)

- **Automatic** (the default) picks the settings measured for your graphics card
  and RAM. **Custom** lets you change everything; each change is saved at once.
- With X2Win CNF or X2Win (NVIDIA): DLSS, frame generation, **GET NVIDIA FILES** (NVIDIA's
  DLSS files, about 70 MB, once) and **CLEAR F1 MENU SETTINGS**.
- With X2Win's own engine: graphics quality, console profile (Series X or S),
  brightness, output resolution, FSR, ray tracing, the graphics card, shader
  workers, keyboard and mouse, and the renderer patches.

### Controls

![Controls: GTA V's keys, rebindable](docs/images/launcher-controls.png)

- **CONTROLS** sets the keyboard and mouse like GTA V on PC, for both engines:
  click a key, then press the new key or mouse button. On foot and driving have
  their own keys; getting in or out of a vehicle (F) switches between them, and
  F4 switches them back if they get out of step.

### Share your settings

![Settings: share settings](docs/images/launcher-share.png)

- **EXPORT SETTINGS**, at the bottom of Settings, saves all your settings in one
  file: the launcher's, the in-game menus' (F10 in X2Win Vodka and CNF, F1 in
  Darner) and your keys. Send it to a friend, or keep it as a backup.
- **IMPORT SETTINGS** loads such a file. Your game folder, Steam key, graphics
  card and saves are never in it and stay as they are; each file it replaces is
  kept beside it as `<name>.before-import-<time>`.

### Add to Steam, pin to the taskbar

| | |
|---|---|
| ![Add to Steam](docs/images/launcher-steam.png) | ![Pin and shortcuts](docs/images/launcher-pin.png) |

- **ADD TO STEAM** adds the game, or the launcher, to your Steam library with a
  cover, banner, background and icon made from your own game files (no account
  or key needed; SteamGridDB community art is optional).
- **PIN & SHORTCUTS** pins **Play GTA VI** or the launcher to the taskbar (with
  Windows 11's own prompt), the Start menu or the desktop.

### Extras: other people's mods

**EXTRAS** lists mods made by others (`extras/extras.json`). Each one is fetched at
a fixed version and built here from its own source (on C:, in
`%LOCALAPPDATA%\x2win\extras`); nothing ready-made is downloaded. **INSTALL**
builds it once, then a switch turns it **on and off** at any time:

| Extra | Engine | What ON does |
|---|---|---|
| [ViceX](https://git.gtahub.st/Draco/ViceX-darner) | X2Win (NVIDIA) | starts its trainer beside the game at PLAY (F5); it loads through Darner's own mod loader, which X2Win CNF does not have |
| [Z-ROX](https://git.gtahub.st/recklessfish/Z-ROX--mod-menu), [Z-ROX Plus (v2)](https://git.gtahub.st/recklessfish/Z-ROX--mod-menu-v2) | AMD | starts its mod menu beside the game at PLAY (F4); one of the two at a time |
| [Menyoo DX12](https://git.gtahub.st/github/joeplenty--menyoo-dx12), [VTBR DX12](https://git.gtahub.st/UgBr/vtbr-dx12) | every engine (not yet tried in the game with X2Win CNF) | puts its `dxgi.dll` beside the engine; OFF moves it aside; one at a time. Built from source its address table (`rvas.json`) is empty, so the trainer options need a filled-in one |
| [Lucia Nude Mod 2.0](https://codeberg.org/Doinkerz/Lucia-Nude-Mod-2.0), [Mandy Nude Mod](https://git.gtahub.st/SloppyBro/mandy-nude-mod) | every engine | 18+, hidden until you confirm your age. The mod's own script edits `packs.rpf`, checked against hashes; OFF puts the original bytes back |

[OpenVI](https://git.gtahub.st/github/TheoBIET--OpenVI) and the
[GTA VI asset format notes](https://git.gtahub.st/github/walkthestars--GTA6-Asset-Info)
are listed under Tools, with a link to their pages. A copy of each source is kept in
`%LOCALAPPDATA%\x2win\sources`, so it still builds if its repository is taken down.
The script behind the page is `scripts/extras.ps1` (`-Id <id> -Action install|on|off|remove|status`).
Story mode only: none of these is for online play.

## How fast it is

It is a work in progress. The CPU matters more than the graphics card: the
thread that sends the game's work to the card is usually the limit. On an RTX
5070 Ti laptop with a Ryzen AI 9 365 and 32 GB of RAM, VIctory-NVIDIA (before Darner) rendered
about 10 frames a second in the opening, about 38 shown with 4x frame
generation. Frame generation makes motion smoother, but the game doesn't respond
any faster. 32 GB of RAM is the minimum; close other programs while playing.

## For testers (PortWatch and others)

**Test X2Win's own engine.** On NVIDIA cards the launcher picks X2Win CNF,
X2Win's fork of CNF/LarpCity (report what is CNF's own to LarpCity). What is
new here is X2Win's engines and the launcher.

1. Install with the commands at the top of this page. Your own copy of the game
   only; never share or ask for game files or builds.
2. In the launcher: **SETTINGS > Custom**, then:
   - **Engine:** X2Win
   - **Console:** Series X
   - **FSR upscaling to 4K:** Quality (it renders at 1440p and upscales to 4K,
     PortWatch's base)
   - **Ray tracing:** off (or on: say which in your report)
   - leave the rest as it is
3. Press **PLAY**. The first start builds shaders and can stay black for minutes:
   wait, don't report that as a hang. Test from a second start.
4. Press **F3** for the stats. The first number is the real frame rate.
5. Play the opening, then walk or drive for at least 10 minutes.

What to report:

- How far it gets: doesn't start, main menu, in the world, or playable (you
  controlled a character).
- Real fps while playing (from F3), and any crashes, with how long it ran.
- Video memory and RAM use (Task Manager > Performance) while playing.
- Graphics problems: missing textures, stretched triangles, black or flickering
  areas, low-detail characters.
- Your graphics card, CPU, RAM and Windows version.
- Evidence: a screenshot with F3 on, and for crashes, the newest log from
  **OPEN LOGS**.

The game's process is `victory.exe`.

## What X2Win changes in its engine

X2Win's own engine is Belobug's [VIctory-Belobug-AMD](https://github.com/Belobug/VIctory-Belobug-AMD)
(described below; it already carries pull requests from many people), with these
changes on top. Darner is not changed.

Made for X2Win:

- **Settings for each PC** (`scripts/detect.ps1`): finds the graphics card and RAM and
  picks the switches measured for them, including the Series S profile for PCs
  with 32 GB of RAM (NVIDIA on 32 GB: issue #346 there).
- **NVIDIA speed fix** (`shadow::exact`): copies of views' own bytes are reused and
  made outside the lock: about 2,400 down to about 130 ms a frame of recording on
  an RTX 3080.
- **Fewer glitches and stalls**: fixes in the shadow copies and draws for
  stretched triangles and for stalls while driving.
- **Performance mode** (`VICTORY_LOD_SCALE`, `scripts/quality.ps1`): patches the
  title's draw distance. Experimental: it does not lower the draw count yet.
- **The launcher and setup**: `launcher/` (Rust, egui), `scripts/setup.ps1`,
  `scripts/build-launcher.ps1`. `X2Win Launcher.exe --screenshots <folder>` saves
  the pictures above.

Brought in from other forks and pull requests:

- **Memory switches for 32 GB PCs** (JFIREonFIRE, PR #394 there), all off by default.
- **Faces move**: `_d16` accesses read integer views in tables (from
  avatarmanz/VIctory-7900XTX#114).
---

# The engine: VIctory on an RX 7900 XTX (from upstream)

The rest of this page is the description of the engine X2Win builds on, from
the forks it follows. The launcher does all of the steps below for you.

A fork of [VIctory](https://github.com/Marvisak/VIctory), a compatibility layer
that runs an Xbox Series title natively on Windows from files the user supplies.

## The goal

**A stable 30 fps or more without ray tracing, then as high a frame rate and as
low frame times as the PC allows**, on an AMD RX 7900 XTX first and on PCs with
32 GB (later 16 GB) of RAM.

The way there is **porting, not emulating**: patching the title's renderer so it
behaves the way a PC renderer does, rather than having the layer watch and copy
the console's shared memory every frame. Shaders are translated ahead of time
into a versioned store that is kept between builds. Ray tracing stays optional
and off by default. The picture comes after the frame rate: texture pop-in and
lighting that is too bright or too dark when walking indoors are next in line.

**This repository contains no game files, code or assets.** You need your own
copy of the game. It is not affiliated with or endorsed by the game's developer
or publisher.

## Where it stands (2026-11-26)

The measurements below come from one Windows 11 PC with an Intel i9-12900K,
64 GB of system RAM and a Radeon RX 7900 XTX (24 GB of dedicated video memory).
Ray tracing was off for these runs.

| | |
|---|---|
| City street, Series S profile, renderer patches 1, 2, 5, 6 and 7 on | about 45 ms a frame (about 22 fps, 44.9 ms in run merge-5) |
| Same, patches 1, 2, 5 and 6 | 45.6 ms, p95 47 ms |
| Same, patches 1, 2 and 5 | 47.3 ms (about 21 fps), p95 49 ms |
| Series X profile, patches 1+2 | about 53 ms (about 19 fps) |
| Same scene before the patches | 57-75 ms (13-17 fps) |
| Shaders the title uses that translate | all of them (25,790 of 25,985; the rest are unused geometry shaders) |
| Memory | about 30 GB of private memory, 10.5 GB of VRAM: **64 GB of RAM recommended** for now |

It started at 280 ms a frame in the same scenes three days earlier. What sets
the frame now is the one thread that submits the title's work to the card
(about 40 ms); the card itself needs about 36 ms and now waits about 7 ms a frame with nothing queued.

### Reports from other GPUs

| GPU and build | What the contributor observed |
|---|---|
| Radeon RX 9060 XT (16 GB), `cd8dfc0` with local changes | In the same Series X interior at 1080p, the game averaged 19.8 fps with ray tracing off and 15.6 fps with it on. Indirect lighting showed white patches and dark smears. [Run settings and results](https://github.com/Belobug/VIctory-Belobug-AMD/issues/313) |
| GeForce RTX 3090 (24 GB), `a-publier@cd8dfc0` | The prison rendered. Two warm Series S runs averaged 545 and 532 ms per frame. The contributor reported 10.0 and 10.2 GB of VRAM in those runs. [Run settings and results](https://github.com/Belobug/VIctory-Belobug-AMD/issues/333) |
| Intel Arc B580 (12 GB), revision unreported | Startup and initial menu navigation worked. Further menu interaction slowed to about 0.7 fps before D3D12 device removal. [Crash report](https://github.com/Belobug/VIctory-Belobug-AMD/issues/98) |

The 10.5 GB of VRAM in the RX 7900 XTX table is the usage reported for that run.
Memory use and frame time depend on the scene and settings. The [ray-tracing notes](docs/fork-ray-tracing.md)
describe which lighting paths run and the remaining rendering issues.

### Renderer patches (off by default while they are tested)

| Switch | What it does |
|---|---|
| `VICTORY_PORT_CONSTANTS=1` | The title's 174 MB constants heap is read by the card where the title writes it: no uploads, no fills |
| `VICTORY_PORT_DESCRIPTORS=1` | The title's descriptor-table stores are patched (byte-checked) to report the slots they write, instead of a scan of ~600,000 slots a frame |
| `VICTORY_PORT_CBV=1` | Translated shaders read constant buffers in place as raw bytes (~22,000 fills a frame to none; -4.7 ms) |
| `VICTORY_PORT_GUARD=1` | The write guards' lock is shared by faults and refreshes, with a claim per 64 KiB block; the submission's planning runs beside it (title threads' waits 29 ms to ~2 ms a frame; -2 ms) |
| `VICTORY_PORT_JOURNAL=1` | The heaps' records are asked for at the title's submit, and the journal's notes are split into 64 parts with locks of their own (the submit thread's waits ~5 ms + 1 ms to ~0.3 ms; -1 to -3 ms) |
| `VICTORY_UNORDERED_NOW_KB=1024` | Black ground and cloth: small textures written only through unordered access (the terrain's page table) get their host copy when their view is written, not never (from Darner, by way of hotscarlett) |
| `VICTORY_PRELUDE_RECHECK=1` | Faces in cutscenes: a first upload of a texture the card already wrote (a baked skin) is left out instead of covering it with empty memory (after Darner and hotscarlett) |
| `VICTORY_RAYMISS_SKIP=1` | Floors: the reflections' miss pass for opaque and transparent surfaces is left out while rays find nothing (no white grain on floors at grazing angles; two passes less). Water's still runs (from Darner, by way of hotscarlett) |
| `VICTORY_AMBIENT_ALPHA=1` | White specks and floor glitter: with the indirect-light stand-in on, the particles' light volume is held to the light around (El1xr, ProjectLeonida, VIctory-Neo, by way of hotscarlett) |

### Other switches

| Switch | What it does |
|---|---|
| `--console series-s` | The Series S profile: 1080p output, about 5 ms faster, a softer picture |
| `VICTORY_OUTPUT=1920x1080` | The title renders to that output size itself (Series X profile; about 16 ms less card time) |
| `VICTORY_FRAME_INTERVAL_MS=16.667` | Lets the title go above 30 fps (menus and videos reach 60; the game's clock stays right) |
| `VICTORY_AMBIENT_SETTLE` | How fast light settles after walking indoors (on by default, `250,3`; `0` turns it off) |
| `VICTORY_TEXTURE_STORE=1` | Converted textures kept between runs (about 8 ms a frame for now: off) |
| `VICTORY_KBM_GTA=1` | Optional GTA V PC-style keyboard and mouse mapping on the stand-in pad: `F2` or `` ` `` (`~`) toggles mouse-look and auto-hides the cursor while locked (`Esc`/`P`/focus loss unlocks and restores it), LMB/RMB = RT/LT, MMB/`C` = R3, `Shift` = A, `Space` = X, `R` = B, `F` = Y, `Tab` = LB, `Q` = RB, `Ctrl` = L3, `E` = D-pad Right, `V` = View. Tune with `VICTORY_MOUSE_SENS` (default `1.0`) and `VICTORY_MOUSE_INVERT_Y=1` (or pass via `scripts\play.ps1 -More @{VICTORY_KBM_GTA='1'}`) |

What is known to be wrong:

- Trees, signs and far objects flicker in the distance in some places.
- Lighting is too bright or too dark after walking indoors, until the title has
  run for a while; rooms with little direct light are too dark without `-RayTracing`.
- Textures of what just came into view appear late while the title streams.
- The first run of a new build stutters while the driver makes pipelines
  (`victory warm` makes them ahead).
- Recording a frame in the world makes the title's own watchdog end it.

## How to run it

You need Windows 10/11 x64, a CPU with AVX2, a Direct3D 12 GPU with shader
model 6.6 and mesh shaders, Rust (the toolchain is pinned), the MSVC build
tools, and your own dump of the title.

You need Git first: <https://git-scm.com/download/win>. Then, in PowerShell:

```powershell
git clone https://github.com/X2Win-scarlett/X2Win
cd X2Win
copy victory.example.toml victory.toml      # then set your paths, outside this folder
cargo build --locked --profile diag -p victory --features diagnostics
scripts\play.ps1 -Exe <path of your copy's executable>
```

The launcher requests light device removal diagnostics (DRED) by default with
`-Build diag`. DRED requires `--features diagnostics`. For a release binary
built with that feature, request DRED with
`-Build release -More @{VICTORY_D3D12_DRED='light'}`.

`scripts\play.ps1 -Safe` leaves out the newest, faster ways; try it first when
something is wrong. `-RayTracing` turns the title's ray-traced indirect light on.

For PC FSR 4.1.2, set `[paths].fidelityfx_dir` in `victory.toml` or
`VICTORY_FIDELITYFX_DIR` to the folder containing AMD's signed
`amd_fidelityfx_upscaler_dx12.dll`. Use the DirectX 12 upscaler in
`Kits/FidelityFX/signedbin`. [AMD FSR SDK 2.4.0](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/v2.4.0/Kits/FidelityFX/signedbin)

`scripts\play.ps1 -Exe <path> -Fsr4K quality` selects 2560×1440 input for
the retail 1.0.2.1 Series X 4K SDR profile. `balanced` selects 2258×1270
and `performance` selects 1920×1080. All three output 3840×2160. With
`victory run` directly, set `VICTORY_FSR_4K` to the preset name.
AMD's SDK offers FSR 4.1.2 for some cards only. Where it does not, the
newest FSR 3.1 it offers is used in its place and the log says so; its
picture differs from FSR 4's. Where it offers neither, the run stops
before the title starts and names the versions that were offered.
The log reports the provider at context creation and the actual input and
output sizes at the first successful temporal dispatch. The title profile
and PC FidelityFX bridge were ported from [DexNom/VIctory](https://github.com/DexNom/VIctory/commit/ab34a8b21477c94da2a6cf07249138e8bc84602e).

On a hybrid-graphics PC, the runtime and offline pipeline checks prefer a
high-performance adapter with Shader Model 6.6. The runtime logs its adapter
name, PCI vendor and device IDs, and dedicated VRAM. Set
`VICTORY_D3D12_ADAPTER` to a zero-based DXGI index or part of the adapter's
name to select it explicitly. With the launcher, pass
`-More @{VICTORY_D3D12_ADAPTER='NVIDIA'}`.

Before the first run, ahead of time (both can be stopped and go on later):

```powershell
target\diag\victory.exe shaders <the shader archives>   # every shader translated, minutes
target\diag\victory.exe warm --used                     # pipelines earlier runs drew with, for a new driver or build
```

Commands, debugging switches and upstream's own description:
[docs/README-fxceless.md](docs/README-fxceless.md). Every `VICTORY_...` switch is
described in a comment where it is read.

## What is different here

In short; the reasons and the measurements are in [docs/findings.md](docs/findings.md).

- **List calls are written down, not carried out, on the title's threads**
  (`VICTORY_THIN`): eight threads of ours translate them.
- **Submissions are prepared by a thread of ours and joined**
  (`VICTORY_ASYNC_SUBMIT`, `VICTORY_JOIN_PARTS`), with what can be spread over
  threads spread: refreshes, compares (AVX2), descriptor records, landings.
- **What shaders wrote comes back beside the write guards**, by the dwords that
  changed, on a thread of its own (`VICTORY_RELAY`, `VICTORY_LAND`).
- **Buffer fills that need bytes still on the card are done on the card**
  (`VICTORY_CARD_STEPS`) instead of waiting for it.
- **The title's writes are caught more cheaply**: one view opened at a fault,
  blocks that rest, places in the title's code that look before they write.
- **Textures go up on a copy queue of their own** and a slot shows one only after
  its upload ran, which also ended a device loss that came every 15 minutes or so.
- **Boats float**: textures that shaders write and the title's CPU reads go back
  to title memory (from fxceless and Geckomacabre, on by default here).
- **Frame record and replay** with per-pass times and shader variants compared
  turn by turn ([docs/replay.md](docs/replay.md)).

## Credits

This is a tree of other people's work with more on top. The history is kept, and
commits taken from elsewhere name the commit and its author.

- **[VIctory](https://github.com/Marvisak/VIctory)** by Marvisak and its
  contributors: the loader, the runtime services, the Direct3D 12 back end and
  the shader recompiler.
- **[fxceless/victory-fork](https://github.com/fxceless/victory-fork)**: the fork
  this one started from, and the people whose pull requests it carries.
- **[DexNom/VIctory](https://github.com/DexNom/VIctory)**: ray tracing fixes,
  cube gradients, sparse textures.
- **[Belobug/VIctory-Belobug-AMD](https://github.com/Belobug/VIctory-Belobug-AMD)**:
  the ambient light idea, pipeline workers, and work by romainhedouin.
- **CNF/LarpCity** ([larpcity/larp](https://github.com/larpcity/larp), from CNF's
  original `larp`; GPL-3.0-or-later): X2Win CNF, the engine the launcher plays
  with on NVIDIA cards, as X2Win's fork of it (`engines\cnf`, branch `x2win`; built
  from its source, none of its code is in this tree).
- **[skuza-oss/vodka](https://github.com/skuza-oss/vodka)** (a LarpCity fork; GPL-3.0): X2Win Vodka,
  another NVIDIA engine in the launcher, as X2Win's fork of it (`engines\vodka-x2win`; Setup builds it
  from its source and `engine-patches\vodka-x2win`, none of its code is in this tree).
- **[VGLALALA/vodka-rdna](https://github.com/VGLALALA/vodka-rdna)** (VODKA for AMD Radeon cards,
  with fixes by lalatarkas; GPL-3.0): Vodka RDNA, the other AMD engine in the launcher
  (`engines\vodka-rdna`, built from its source; none of its code is in this tree).
- **LarpCity's AMD build** ([larpcity/larp](https://github.com/larpcity/larp), branch
  `release/amd-v1.3.1`): LarpCity (AMD), the engine the launcher plays with on AMD cards
  (`engines\larpcity-amd`, built from its source), and LarpCity's `main` as LarpCity (NVIDIA)
  (`engines\larpcity-nvidia`).
- **[TrustNo1/Darner](https://codefloe.com/TrustNo1/Darner)** (VIctory-NVIDIA's
  continuation, on readmet3xt-lab's foxhound): X2Win (NVIDIA), X2Win's NVIDIA engine
  before CNF, still selectable (built from its own source; none of its code is in
  this tree). X2Win CNF carries controls and looks ported from X2Win's Darner fork.
- **[FQY55kai/ZJOU-VICTORY](https://github.com/FQY55kai/ZJOU-VICTORY)**.
- **[myokex/victory-amd](https://github.com/myokex/victory-amd)**: the guard over
  every view of a page (with Spexivus, joroyt and tightfall), and Joshua Odom's
  reads into title memory.
- **Geckomacabre** and **cxy0072019-sketch**: the texture read-back.
- **[XCL](https://github.com/ivall/xcl)** (GPL-2.0-only) was read for how the same
  title behaves under another layer; no code of it is here.
- This fork's changes were made with [Claude Code](https://claude.com/claude-code).

## License

GPL-3.0-or-later, as VIctory. See [LICENSE](LICENSE); the one file that is not
covered is named in [docs/asset-policy.md](docs/asset-policy.md).
