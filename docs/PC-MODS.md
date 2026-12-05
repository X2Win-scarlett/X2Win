# PC mods: compatibility and validation

Reviewed 2026-12-05. A PS5 feature showcase is useful as a feature list, but
its ELF/PRX files are not Windows DLLs and its game offsets are not Xbox
bindings. AI authorship does not establish compatibility or correctness.

## Sources worth using

- [ViceHook and ViceMenu](https://github.com/0x000NULL/vicehook): MIT code,
  a native-call SDK and story-mode trainer targeting Xbox v1.0.2.1 under
  VIctory. Player, weapons, vehicle, teleport, weather/time and other menu
  features already exist. Its separate overlay avoids depending on a
  translated in-game UI. Our optional build preserves that menu and adapts
  the old image-name lookup to Darner. Native metadata has a separate
  CC BY 4.0 attribution requirement. Reviewed commit:
  `1328ab43e09f8193a941a4909dd22ff9f5b419ee`.
- [GTA 6 Mod SDK](https://github.com/KillianG/gta6-mod-sdk): MIT, a C ABI,
  signature-checked Xbox build bindings and callback isolation. Its documented
  vehicle spawning is disabled because it can crash later; do not expose it
  as a working feature. Its menu overlay has frame-generation limitations.
  Reviewed commit: `0f89a9a` (local source review checkout).
- [Save Garage](https://github.com/NotHGM/save-garage): GPL-3.0, local save
  editing, backups and import/export. The current README explicitly marks
  Xbox/VIctory/Whiplash editing experimental. Treat it as a separate opt-in
  save tool, using copies, rather than automatically modifying live saves.
  No save conversion was performed. Reviewed commit:
  `dcdb5efa49f12a928abc99b80f22f10319478c39`.
- [CptnTrainer](https://github.com/CptnMathh/CptnTrainer) and
  [gta6master](https://github.com/oakboat/gta6master): further source-review
  candidates. Not built, installed or declared compatible here.

## The six supplied videos

Titles/descriptions were retrieved from YouTube metadata; these notes do not
claim a frame-by-frame viewing or reproduction of their demonstrations.

- [1pP-Lc16S4c](https://www.youtube.com/watch?v=1pP-Lc16S4c): PS5 save
  modification through a commercial service; no reusable runtime source
  identified in its description.
- [6fxNmM_Bvos](https://www.youtube.com/watch?v=6fxNmM_Bvos): Americas menu
  installation on a jailbroken PS5. Console loader instructions do not
  establish PC compatibility.
- [vqgkoqhqQkM](https://www.youtube.com/watch?v=vqgkoqhqQkM): links to
  Save Garage, the useful source-code lead listed above.
- [vd1jOGuJoxI](https://www.youtube.com/watch?v=vd1jOGuJoxI): Leonida v0.6,
  XML outfits/vehicles/favorites; description specifies PS5 only. The user's
  existing ZIP contains the console loader and documentation, not the core
  menu's C/C++/Rust source. No console payload was executed.
- [xF_c4FWxNgU](https://www.youtube.com/watch?v=xF_c4FWxNgU): an older
  Leonida v0.2 PS5 installation guide; not evidence of a newer PC port.
- [7aC-JoAogCg](https://www.youtube.com/watch?v=7aC-JoAogCg): Americas v0.1
  on PS5 firmware 13.60. The description warns that VI-Patch conflicts with
  that menu. Neither the console patches nor their executable addresses
  should be copied directly to the Xbox build.

## Implementation and limits

[X2Win Assist](../mods/x2win-assist/README.md) builds a PC-native Rust plugin
plus the source-built ViceMenu. It is separate from Leonida and must not be
advertised as a complete port. Its experimental vehicle-engine start request
is not a verified hotwiring bypass: the title may maintain interaction state
separately from engine state. Automatic assistance is off until explicitly
enabled. Manual input remains available.

Required validation: exact title build, complete native bindings, plugin
load/unload, actual driver's seat, passenger exclusion, entry/exit,
character switch, hotwire UI completion, mission vehicles, and an A/B frame
time run. Unit tests cover the assistance policy only. They do not prove
the game's inferred native signatures or complete gameplay behavior.

No mods were installed into the player's normal profile during this review.
Experiments use a separate profile and copied saves. Console payloads,
game data, metadata downloads and build binaries stay outside Git.

Validation completed: ViceHook's offline scan matched 6,820 bindings in the
user's Xbox executable; its parser/tracer and dummy-plugin reload tests
passed; all five Rust assistance-policy tests passed; release DLL built.
The first runtime smoke test exposed the old image-name lookup. After the
compatibility adaptation, an isolated 25-second startup showed the correct
build, the native scan, tick-hook installation, both plugins loaded, and the
overlay attached. It did not reach the scored world or exercise hotwiring.
No conclusion about a playable trainer or a frame-time improvement follows
from that startup check.

## Performance remains separate

The streaming/cache fixes have compiled, but the first rebuilt-runtime test
(`streaming-fixes-a1`) stopped at the RAM floor before a scored gameplay
window. It supplies no FPS or hitch improvement claim. The earlier partial
baseline was about 31.7 FPS with hitches in a cinematic, and was not a stable
gameplay performance pass. The follow-up captures also remained cinematic;
no controllable boat checkpoint has been verified yet. The benchmark now
accepts a dated control-evidence marker and refuses gameplay scores until
that proof is supplied when requested. Trainer work must not be presented
as a solution to streaming freezes.
