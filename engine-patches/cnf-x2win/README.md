# X2Win's CNF changes

Our commits on LarpCity, as patches (the full engine history is too large to push here).
Setup and the updater build X2Win CNF from them, the way they build Darner from `engine-patches\darner`.

- Base: `cc87ef841f62ecbb421258c662a156ce0e08e13e` of https://git.larpcity.xyz/larpcity/larp (LarpCity, 2026-12-10).
- `manifest.json`: the base commit, every patch's SHA-256 and the exact source tree they make.
  `scripts\apply-engine-fixes.ps1 -Manifest engine-patches\cnf-x2win\manifest.json` checks all three.
- Setup (NVIDIA cards): downloads LarpCity into `engines\cnf`, pins the base, applies the recipe, builds `larp.exe`.
  If every host is gone it uses this PC's safety copy (`%LOCALAPPDATA%\x2win\sources\larp.bundle`, from `scripts\save-sources.ps1`).
- Update: when this folder changes, `scripts\upgrade-engine.ps1 -Recipe cnf-x2win` moves a checkout Setup made to the new recipe and rebuilds it.
  A checkout with its own commits or edits is left alone, and Setup does not rebuild it either.
- New engine changes: commit them on the engine branch, then
  `scripts\make-engine-recipe.ps1 -EngineRoot <that checkout> -Recipe cnf-x2win` rewrites the patches and manifest (it proves they rebuild HEAD's tree first). Commit this folder.
- By hand: `git am engine-patches/cnf-x2win/*.patch` on a checkout of the base commit.
- Our Darner changes are on the `engine-darner` branch of this repo.
