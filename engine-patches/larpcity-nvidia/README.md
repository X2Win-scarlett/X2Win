# LarpCity (NVIDIA)

Upstream LarpCity as it is, for NVIDIA cards: [larpcity/larp](https://github.com/larpcity/larp),
branch `main` (GPL-3.0). A choice in the launcher (Settings > Engine) beside X2Win Vodka, the
automatic NVIDIA engine, and X2Win CNF (X2Win's changes on this same source).

No X2Win patches: `manifest.json` pins the upstream commit (`base_commit`) and its source tree
(`result_tree`). Setup downloads exactly that (`scripts\get-engine.ps1`) when asked, builds it
(`cargo build --locked --release -p larp`) into `engines\larpcity-nvidia`, and the launcher starts
its `target\release\larp.exe` with the same settings, saves and NVIDIA DLSS files as X2Win CNF.
Its shader cache is its own (`%LOCALAPPDATA%\x2win\cnf\cache-larpcity-nvidia`).