# LarpCity (AMD)

LarpCity's own build for AMD Radeon cards: [larpcity/larp](https://github.com/larpcity/larp),
branch `release/amd-v1.3.1` (GPL-3.0). The launcher's automatic engine on AMD cards (since
2026-12-12), and on cards that are neither NVIDIA nor AMD.

No X2Win patches: `manifest.json` pins the upstream commit (`base_commit`, the head of
`release/amd-v1.3.1`) and its source tree (`result_tree`). Setup downloads exactly that
(`scripts\get-engine.ps1`). Its replacement shaders are in its own repository and its build
compiles them.

Its runtime files are not in its source (LarpCity's packages carry them): AMD's FSR (`fsr\`, its
upscaler and frame generation) and Microsoft's D3D12 runtime (`D3D12\`; without it larp.exe uses
Windows' own). X2Win's `scripts\get-runtimes.ps1` fetches both, checked by SHA-256 and signature;
Setup, Update and the launcher's first start run it. Without FSR there is no upscaler of its own.

On an integrated Radeon (under 4 GB of its own memory) the launcher starts it with
`--stream-budget 4000`: its automatic budget is a third of the chip's own memory (96 MB on a
Radeon 880M), too little for the title, which then breaks at `+0x2219650` during the boot screens.