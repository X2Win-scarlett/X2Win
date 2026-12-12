# X2Win: playing your own copy of GTA VI (Xbox Series version) on a PC

This guide takes you from nothing to the game in your Steam library. It takes
about 30-60 minutes the first time, mostly waiting for downloads and builds.

**You need your own copy of the game, taken from your own console.** This
project gives you the program that runs it. It contains no game files, and none
are shared or downloaded for you. It is not affiliated with or endorsed by
Rockstar Games or Take-Two. Do not ask anyone for game files.

---

## 1. What your PC needs

| | Minimum | Recommended |
|---|---|---|
| Windows | 10 or 11, 64-bit | 11, 64-bit |
| CPU | any with AVX2 (Intel 4th gen / AMD Ryzen or newer) | 8 cores or more |
| Graphics card | DirectX 12 with Shader Model 6.6 and mesh shaders: **NVIDIA RTX 20-series**, **AMD RX 6000-series** or newer | 12 GB of graphics memory or more |
| RAM | 32 GB | 64 GB |
| Disk | your game's size plus about 30 GB for the build and caches, on an SSD | NVMe SSD |

Your graphics driver should be up to date. Windows 10 needs the DirectX 12
Agility SDK for this; Windows 11 does not.

**How fast is it?** It is a work in progress. Expect anything from under 5 fps to
over 20 fps, depending on your PC and the scene. The CPU matters more than the
graphics card: a laptop with an RTX 5070 Ti and a Ryzen AI 9 365 renders about
10 fps in the opening (about 38 shown with frame generation). With 32 GB, close your
browser, Discord and other programs while you play: when memory runs out the
game drops to a few fps and the sound stutters.

---

## 2. Your copy of the game

Put your copy of the game in a folder of its own, for example
`D:\Games\GTA VI`. That folder must contain `game_scarlett_master.exe`,
`shaders.rpf` and the game's other files. Keep it **outside** the X2Win folder.

This guide does not cover how to copy a game off a console.

---

## 3. Install X2Win

You type nothing yourself: you paste one line, and X2Win downloads and sets
itself up. Every Windows 10 and 11 PC already has PowerShell; you do not need to
download it, and you do not need to install Git first (the installer does).

**a. Open PowerShell.**

1. Press the **Windows key** on your keyboard (or click the **Start** button).
2. Type `powershell`. You do not need to click anywhere first: the search starts
   when you type.
3. Click **Windows PowerShell** in the results (or press **Enter**). Do not pick
   "Run as administrator"; it is not needed.

A window opens with a line like `PS C:\Users\YourName>` and a blinking cursor.
That is PowerShell. (On some PCs it opens inside **Terminal**; that works the
same.)

**b. Paste this line and press Enter.**

```powershell
irm https://raw.githubusercontent.com/X2Win-scarlett/X2Win/main/scripts/install.ps1 | iex
```

1. Copy the whole line: select it, then press **Ctrl+C** (or use the copy button
   next to it).
2. Click once inside the PowerShell window.
3. **Right-click** once inside the window (that pastes), or press **Ctrl+V**.
4. Press **Enter**.

**c. Answer its questions.** A question ending in `[Y/n]` means yes when you
just press **Enter** (type `n` and **Enter** for no). Say yes to all of them:

- *Install Git now?* / *Install Rust (rustup) now with winget?* /
  *Install the Visual Studio 2022 Build Tools with C++ now (a few GB)?*: press
  **Enter**. If Windows asks "Do you want to allow this app to make changes to
  your device?", click **Yes**. The build tools take a while.
- *X2Win will go in D:\X2Win (it needs about 30 GB). Press Enter to use that
  folder*: press **Enter** (or type another folder, like `E:\X2Win`, then
  **Enter**).
- A window opens asking for **your game folder**: pick the folder from step 2
  (the one with `game_scarlett_master.exe`) and click **OK**. If you do not see
  it, it may be behind the PowerShell window.
- *Download Darner's source ...*, *... build X2Win CNF ...*, *... build X2Win
  Vodka ...?*: press **Enter**.

Then leave the window open and let it work. It:

1. **Builds the program.** 5-15 minutes the first time.
2. **Translates the game's shaders.** A few minutes, once.
3. **Builds the launcher** with the GTA VI icon, made from your own game files.
   It puts **X2Win Launcher** on your desktop, and both **X2Win Launcher** and
   **Grand Theft Auto VI** in the Start menu.

**If it stops with red text**, read the last red line: it says what is missing.
Fix that, then open the X2Win folder (for example `D:\X2Win`) and
**double-click `Setup X2Win`**: it carries on from where it stopped. Pasting the
line from step b again does the same.

<details>
<summary>Doing it by hand instead (for people who know Git)</summary>

```powershell
git clone https://github.com/X2Win-scarlett/X2Win D:\X2Win
& 'D:\X2Win\Setup X2Win.cmd'
```

Without Git you can also click **Code > Download ZIP** on the GitHub page,
extract it, and double-click `Setup X2Win` in the extracted folder. That copy
cannot update itself; the line from step b can.
</details>

---

## 4. When it is done

When it says **All set**, you are done.

---

## 5. Play

Open **X2Win Launcher** from the desktop and press **PLAY**.

- The first time in the game is slow and stutters for a while: your graphics
  driver builds its shaders. It gets better the more you play.
- If the screen stays black but you hear sound, wait: it is still building.
- Controller: plug in an Xbox controller before you start.
- Keyboard and mouse: turn on **Settings > Controls > Keyboard and mouse**.
  Press **F2** or **~** in game to lock the mouse for looking around.

### Settings

- **Automatic** (the default) picks the best settings for your graphics card and
  RAM. Most people should leave it on.
- **Custom** lets you change everything. Changing any setting switches to
  Custom, and every change is saved as soon as you make it:
  - console profile: Series X is sharper, Series S is faster and uses less memory;
  - output resolution, FSR upscaling to 4K, brightness;
  - ray-traced lighting, which is slower;
  - which graphics card to use;
  - the renderer patches, the pipeline wait and the number of pipeline workers;
  - safe mode, the performance overlay, and keyboard and mouse.
- **RESET TO RECOMMENDED** puts everything back.
- **SHARE SETTINGS**, at the bottom: **EXPORT SETTINGS** saves all your settings
  (the launcher's, the in-game F10 and F1 menus', and your keys) in one file you
  can send to a friend. **IMPORT SETTINGS** loads one. Your game folder, Steam key
  and graphics card are never in the file, and the files it replaces are kept
  beside them (`.before-import-<time>`), so nothing is lost.

### The engines: picked for your graphics card

X2Win can play the game with several emulators, and picks one for your graphics card.
The setup asks before it downloads and builds each one.

- **NVIDIA card:** **X2Win Vodka** (X2Win's changes on
  [VODKA](https://github.com/skuza-oss/vodka), `engines\vodka-x2win`). Where it isn't
  built: **X2Win CNF** (`engines\cnf`), then **X2Win (NVIDIA)**
  ([Darner](https://codefloe.com/TrustNo1/Darner), `engines\darner`). **LarpCity
  (NVIDIA)**, upstream [LarpCity](https://github.com/larpcity/larp) as it is
  (`engines\larpcity-nvidia`), is another choice: the setup offers it on NVIDIA PCs.
- **AMD card:** **LarpCity (AMD)**, LarpCity's own AMD build
  (`engines\larpcity-amd`). Where it isn't built: **Vodka RDNA**, VODKA made to run
  on Radeon cards ([VGLALALA/vodka-rdna](https://github.com/VGLALALA/vodka-rdna),
  `engines\vodka-rdna`). The first start of either fetches Microsoft's D3D12
  runtime and AMD's FSR files (once, from Microsoft and AMD, each file checked).
  On Radeon graphics built into the processor, the launcher gives the game the
  memory it needs from the PC's RAM.
- **X2Win (AMD, old)**, from Belobug's AMD version, is the first AMD engine. It is
  kept for anyone who wants it, but it only plays when you choose it, or when no other
  engine is built.

The launcher and **Play GTA VI** make the same choice. To pick one yourself,
use **Settings > Engine**. They all use the same saves, and the saves are copied to
`x2win-save-backups` in the save folder each time the engine changes.

With X2Win Vodka and X2Win CNF, **Settings** shows their own options:

- **DLSS** sharpens the picture, but doesn't raise the frame rate on every PC.
- **Frame generation** adds in-between frames, so motion looks smoother, but
  the game doesn't respond any faster. It turns DLSS on.
- Both need NVIDIA's DLSS files: **GET NVIDIA FILES** downloads them once
  (about 70 MB, from NVIDIA's own GitHub).
- In the game, **F10** opens the engine's menu: resolution, frame-rate cap,
  texture detail, ray tracing and controls.

With LarpCity (AMD) and Vodka RDNA, the F10 menu in the game also has AMD's FSR
upscaling and frame generation. Settings that only the old X2Win
(AMD) has, like graphics quality and the renderer patches, are hidden for the
other engines. Keys: the launcher's **CONTROLS** page writes them for every engine.

### Add it to Steam

Press **ADD TO STEAM** in the launcher and choose:

- **This launcher**: Steam opens the menu first.
- **The game directly**: Steam starts the game right away with your saved
  settings, using `Play GTA VI.exe`.

Steam closes for a moment while the game is added, then starts again. The
library cover, banner, background and icon are made automatically from your own
game files: no account or API key is needed.

Optional: for community-made artwork instead, make a free key at
<https://www.steamgriddb.com/profile/preferences/api>, paste it into
**Settings > Steam artwork**, and turn on **Use SteamGridDB community art** when
you add the game.

### Pin it to the taskbar, Start or the desktop

Press **PIN & SHORTCUTS**, choose **Play GTA VI** (straight into the game) or
**X2Win Launcher** (the menu), then:

- **TASKBAR**: Windows 11 asks "Pin to taskbar?". Click **Yes**. This needs an
  up-to-date Windows 11. If Windows doesn't allow it on your PC, the launcher
  opens the Apps window: right-click the program and choose **Pin to taskbar**.
- **START MENU**: adds it to Start (All apps) and opens the Apps window.
  Windows doesn't let programs pin themselves to the top of Start, so
  right-click it there and choose **Pin to Start**.
- **DESKTOP**: puts a shortcut on your desktop.

---

## 6. Updating

Press **SETUP & UPDATE** in the launcher, or double-click `Setup X2Win` in the X2Win folder. It
pulls the newest version, rebuilds and translates shaders again.

Fresh NVIDIA installs fetch a pinned Darner source base from its maintained
home, with mirrors as fallbacks, then apply X2Win's checked source-fix recipe.
An existing engine checkout is kept intact and rebuilt, preserving its local
changes. A mirror is a source fallback, not proof that every advertised build
is faster or compatible.

### Optional PC trainer (experimental)

See [PC mods and compatibility](PC-MODS.md) for reviewed sources and limits.
X2Win can build ViceHook/ViceMenu and its own Rust vehicle-assist plugin from
source. These are PC mods, separate from the PS5 Leonida binaries.

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build-assist.ps1 -GameExe 'D:\your-game\game_scarlett_master.exe'
```

That command builds and checks without installing or launching the game.
With the game closed, add `-Install` to install into Darner's normal mods
folder. **F4** opens ViceMenu. **F10** toggles experimental engine assistance,
which starts off. Hotwiring completion is not yet verified. See the
[plugin instructions](../mods/x2win-assist/README.md) for isolation,
uninstallation and build requirements. Preserve a copy of your saves before
trying gameplay-changing mods; no edited saves or PS5 payloads are bundled.

---

## 7. When something goes wrong

| What you see | What to do |
|---|---|
| The setup stops with a build error | Make sure the Microsoft C++ build tools are installed, then double-click `Setup X2Win` in the X2Win folder. |
| "No game_scarlett_master.exe" | Choose the folder that holds the game's files directly, not a folder above it. |
| Very low fps, stuttering sound | Close your browser, Discord and other programs. Use **Automatic**, or **Series S** in Custom. |
| Black screen with sound | Wait a minute: shaders are still being built. |
| The game closes or crashes | Press **OPEN LOGS** in the launcher and share the newest `.log` file when you ask for help. Try **Safe mode** in Custom. |
| It uses the wrong graphics card (laptops) | Settings > Performance > Graphics card: choose your NVIDIA or AMD card. |
| Faces do not move | Known on some cards; it is being worked on. |

---

## Credits

X2Win is a fork of [Belobug/VIctory-Belobug-AMD](https://github.com/Belobug/VIctory-Belobug-AMD),
which builds on [VIctory](https://github.com/Marvisak/VIctory) and many other
people's work (README.md, "Credits"). The NVIDIA speed fixes come from
the reports in that repository's issue #346. GPL-3.0-or-later.
