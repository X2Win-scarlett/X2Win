# LarpCity (AMD)

LarpCity's own build for AMD Radeon cards: [larpcity/larp](https://github.com/larpcity/larp),
branch `release/amd-v1.3.1` (GPL-3.0). The launcher plays it on AMD cards where Vodka RDNA is
not built, and on cards that are neither NVIDIA nor AMD.

No X2Win patches: `manifest.json` pins the upstream commit (`base_commit`, the head of
`release/amd-v1.3.1`) and its source tree (`result_tree`). Setup downloads exactly that
(`scripts\get-engine.ps1`). Its replacement shaders are in its own repository and its build
compiles them.