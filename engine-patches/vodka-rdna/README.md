# Vodka RDNA (AMD)

VODKA made to run on AMD Radeon cards: [VGLALALA/vodka-rdna](https://github.com/VGLALALA/vodka-rdna)
(GPL-3.0), built on VODKA v0.6.1. The launcher's other AMD engine (automatic where LarpCity (AMD) is not built).

No X2Win patches: `manifest.json` pins the upstream commit X2Win reviewed (`base_commit`, the
1.2.2 release: breakable glass on RX 6000 and RX 7000 cards, DirectStorage reads retried when
Windows is short of a resource, FSR frame generation paced more evenly, a shipped list of the
game's pipelines for the first start) and its source tree (`result_tree`). Setup and the updater
download exactly that (`scripts\get-engine.ps1`).

Its repository leaves out VODKA's replacement shaders, which its own launcher downloads ready-made
from VODKA's v0.6.1 release. X2Win takes them from VODKA's source at that release instead
(`extra`: `shaders\` of skuza-oss/vodka at the v0.6.1 commit, `scripts\engine-extra.ps1`), and
the engine's build compiles them (`apps\larp\build.rs`, dxc from the Windows SDK).

On its first start the launcher fetches the runtime files it needs with its own
`scripts\get-runtimes.ps1`: Microsoft's D3D12 Agility SDK and AMD's FidelityFX (FSR), each
checked against its SHA-256 and its publisher's signature.

The launcher also tells it where its build put the shaders (`LARP_SHADER_REPLACE`:
`target\shader-replace`; it looks only beside `vodka.exe` and two folders up, `target` only for a
build with a target triple) and where FSR is (`LARP_FSR_PATH`: it does not look in `fsr\` itself).
On an integrated Radeon (under 4 GB of its own memory) it starts it with `--stream-budget 4000`,
as LarpCity (AMD): its automatic budget is a third of the chip's own memory, too little for the
title. Tested on a Radeon 880M (2026-12-12): starts and runs at the start screen with FSR 4.1.2
and Anti-Lag 2 on.

Reviewed 2026-12-12: the 32 commits on VODKA v0.5.5 change the engine's AMD paths (driver
extension for Anti-Lag 2 through `amdxc64.dll`, FSR pacing, barriers and indirect dispatch
guards), its launcher and docs; no build script, no new crate, nothing that downloads or starts
programs in the engine itself.

Reviewed again 2026-12-12 for 1.2.2 (69 commits on 1.1.1):
- No new crate.
- The build changes are whole-program link-time optimisation, a lock around the shader build's output, and a small C exception guard around the driver's pipeline compiler (`d3d12ma/seh_guard.c`, from LarpCity's AMD port).
- Nothing in the engine downloads or starts programs.
