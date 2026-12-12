# X2Win's Vodka changes

Our commits on vodka (skuza-oss/vodka, a LarpCity fork, GPL-3.0), as patches.
Setup and the updater build X2Win Vodka from them, the way they build X2Win CNF from `engine-patches\cnf-x2win`.

- Base: `b41937665944205050d39aca516887a53b2796c9` of https://github.com/skuza-oss/vodka (VODKA v0.6.3).
- The launcher points X2Win Vodka at its build's replacement shaders (`target\shader-replace`, as
  `LARP_SHADER_REPLACE`): vodka looks for them two folders up from `vodka.exe`, which is `target` only
  for a build with a target triple, and X2Win builds into `target\release`.
- `manifest.json`: the base commit, every patch's SHA-256 and the exact source tree they make.
  `scripts\apply-engine-fixes.ps1 -Manifest engine-patches\vodka-x2win\manifest.json` checks all three.
- Setup (NVIDIA cards): downloads vodka into `engines\vodka-x2win`, pins the base, applies the recipe, builds `vodka.exe`,
  then puts the D3D12 runtime it is built for (Microsoft's Agility SDK 1.620, `target\release\D3D12`) beside it with
  vodka's own `scripts\get-runtimes.ps1` (checksum and signature checked). The launcher fetches that runtime too on
  Vodka's first start if it is missing.
  If every host is gone it uses this PC's safety copy (`%LOCALAPPDATA%\x2win\sources\vodka.bundle`, from `scripts\save-sources.ps1`).
- Update: when this folder changes, `scripts\upgrade-engine.ps1 -Recipe vodka-x2win` moves a checkout Setup made to the new recipe and rebuilds it.
  A checkout with its own commits or edits is left alone, and Setup does not rebuild it either.
- New engine changes: commit them on the engine branch, then
  `scripts\make-engine-recipe.ps1 -EngineRoot <that checkout> -Recipe vodka-x2win` rewrites the patches and manifest. Commit this folder.
- By hand: `git am engine-patches/vodka-x2win/*.patch` on a checkout of the base commit.
