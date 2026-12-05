# Fork review for the laptop freeze investigation

Review date: 2026-12-05. Local base: `07c2f4c`, branch
`x2win-driving-keys`. Hardware: RTX 5070 Ti Laptop GPU, about 32 GB RAM.

The player's baseline is approximately 30 rendered FPS with periodic drops to
0.2 FPS. A successful change must retain that normal speed and reduce the
pauses. Menu FPS, generated frames, a different checkpoint, and interrupted
startup runs cannot establish that result.

## Supplied source archives

All comparisons below read source; no downloaded program was executed.
Fingerprints of archive contents, ignoring their outer directory, show:

- `Darner-main.zip` and `Darner-main(5).zip` have identical contents.
- Darner `(1)`, `(2)`, and `(4)` have identical contents. `(3)` differs.
- The two copies of each XCL variant, Vesper, and SixNG are duplicates.
- Darner `(4)` has exactly the current texture, resource, tile, DirectStorage,
  physical-memory, BCPack, and shadow source files. Its host source differs.
- Darner `(5)` has exactly the current texture, resource, tile, DirectStorage,
  and BCPack files. Its shadow, host, and physical-memory files differ.

These are content comparisons, not a claim that every archive is an ancestor.
Replacing the tree would discard local controls and pool changes without
improving the identical asset paths.

## Candidate changes and existing equivalents

### XCL: direct CPU/GPU memory and NVIDIA driver heaps

Read `gpu/uma.rs`, `hle/d3d12x/uma_driver.rs`, `vram.rs`,
`placements.rs`, and `texture_upload.rs` in `xcl-dev--xcl-main(1).zip`.

XCL opens CPU memory for GPU access in address windows, uses sparse texture
pages, and has an NVIDIA path that instead creates driver CUSTOM write-back
L0 heaps at the same CPU addresses. It also supports mixed GPU_UPLOAD ranges.
The driver path requires initialization before guest threads run, preserves
write-watch behavior, and has difficult restoration and lifetime requirements.
It cannot be transplanted as a single Darner switch.

The [original measured NVIDIA change](https://github.com/xcl-dev/xcl/pull/2844)
reported 0.62 to 3.03 FPS on a desktop RTX 5070 Ti, with roughly 39 GB peak
commit and open graphical issues. XCL's supplied README reports approximately
5 FPS in the newer retail game's world. This is useful memory-placement
evidence, not proof that XCL has solved the whole performance problem.

Darner already has driver-created shared buffers, GPU_UPLOAD scratch and
heap twins, and gated direct placement in `inplace.rs`. Its imported-memory
path has different lifetime and alias tracking. Measure each bridge separately
before replacing it; see `memory-separation.md` and `unified-memory-audit.md`.

### MiniVI: bounded pools and staging retirement

Read its README and `tiles.rs`, `texture.rs`, `resource.rs`, `host.rs`, and
`bcpack.rs`. Distinct candidates include fence-tracked release of CPU texture
staging and reclaim of unused mip tiles. Darner already has a 32/64 MiB
persistently mapped readback pool with retirement in `texback.rs`, pressure
trimming for snapshots, and small texture allocations.

Darner intentionally disables levels-on-demand while foliage flickers. Enabling
it as a universal memory fix would need new image checks. MiniVI's BCPack source
also drops BC2 support present locally and changes stream validation; importing
that file wholesale would remove functionality. No decoder replacement made.

Source: [MiniVI](https://github.com/Androtim/MiniVI).

### Vesper: smaller backing sections and submission work

Vesper's `xmem.rs` splits lazily committed physical allocations into 64 MiB
sections to reduce operating-system view-list contention. Darner currently
creates one section for an allocation and groups slices by section identity.
This is a viable separate experiment, requiring allocation-failure cleanup,
cross-section mapping/copy tests, and preserving whole-section GPU imports.
It has not been ported or measured here.

Its AMD-specific BVH and GPU_UPLOAD choices need independent NVIDIA evaluation.
Its README's performance figures come from an RX 9070 XT with 16 GB VRAM.
Source: [Vesper](https://github.com/monte-alt/vesper).

### VI Launcher and SixNG

VI Launcher provides launch/build management and session reporting, rather
than a replacement graphics-memory implementation. SixNG is an asset extractor
and viewer. Their UI and analysis features are separate from the active
renderer and do not directly fix its frame stalls.

## Local experiments

The diagnostics benchmark now accepts explicit console, resolution, and FPS,
records free physical RAM, stops below a configurable floor (default 6 GiB),
and tracks only the processes descended from its own launch. Partial runs do
not count as successful benchmarks just because they reached one 3D frame.

Initial profile: Series S, 1080to1440, DLSS performance, 60 FPS cap, frame
generation off, four pipeline workers; isolated copy of the player's settings
and copied saves. Runtime output and images are outside the repository under
`%LOCALAPPDATA%\darner\bench`.

- `20261205-010956-series-s-relay0`: reached a 3D scene, then stopped at the
  6 GiB RAM floor while pipelines were compiling. No complete scored window.
- `20261205-011156-series-s-cardall0`: extra system-memory buffer sides off;
  reached the world after 55 seconds, then stopped at the RAM floor. Brief
  frame lines rose from 6.3 to 10.9 FPS, but no complete scored window.
- `20261205-011400-series-s-small-windows`: additionally used 1 MiB windows
  and tails; reached the world after 60 seconds, then stopped at the RAM floor.
  No complete scored window.

None establishes a speed or stability win. Relay, CARD_ALL, and window-size
experiments have not been applied to the player's saved profile. A 6 GiB guard
stopping a run is not itself evidence of harmful paging: a closer baseline
uses a 3 GiB floor, still stopping before physical memory is exhausted.

The NVIDIA launcher comments say relay is left off, but its inherited play
defaults and the player's earlier logs set it to 2. An explicit relay-off
experiment did not reproduce the player's reported speed, so the launcher's
existing behavior is retained pending a fair comparison.

## Closer baseline and rejection decision

`20261205-011539-series-s-original-relay` restored relay 2 and CARD_ALL 1,
kept frame generation off and four workers, and scored 89 smoothness lines
(2,741 rendered presents). Mean of the frame-rate log samples: 31.7 FPS;
median: 33.6 FPS. Frame-time p99: 74.6 ms; p99.9: 173.3 ms. There were 55
hitches and one 172.9 ms pause in the scored window. Driver statistics reported
no generated frames or dropped presents. The RAM guard ended the run near
3 GiB free; peak private memory was 18.3 GiB. It is not a completed stability
pass. One captured cutscene frame was inspected and showed the rendered scene;
that does not prove all graphical defects absent.

`20261205-011854-series-s-relay2-cardall0` changed only CARD_ALL from that
configuration. Its partial window averaged 28.0 FPS, p99 118.1 ms, with two
pauses (longest 223.2 ms). A Windows PowerShell telemetry append failure
interrupted it. Its log and partial report were recovered; its result is
explicitly incomplete. The benchmark now writes telemetry through an explicitly
shared stream, tolerates a transient missed sample, and preserves a summary
after other runtime errors. No CARD_ALL change was promoted. Different window
lengths and scenes prevent treating these figures as a controlled speedup or
regression measurement.

Validation: PowerShell parsing, `git diff --check`, actual automatic starts,
observed RAM-guard cleanup, numeric RAM telemetry (72 valid samples in the
closer baseline), and reanalysis returning exit 1 for interrupted experiments.
No Rust renderer code changed during this pass. No claim of stable, glitch-free
30 FPS is made.

## Gameplay verification correction (2026-12-05)

The player correctly pointed out that the first 500-draw frame is often a
cutscene. Inspected captures confirm that the earlier scored windows were
opening cinematics, not proof of controllable gameplay or congested-area FPS.
Their frame times remain observations of those scenes only.

The rebuilt-runtime cutscene run `streaming-fixes-a2-warm` averaged 28.6 FPS,
with p99 118.7 ms and a 394.7 ms longest gap, before the RAM guard ended it.
The preserved executable's control run averaged 24.4 FPS, with p99 111.8 ms
and a 1,241.3 ms gap; it still had hundreds of pipelines being made. Neither
establishes a controlled gameplay win. Source checkout IDs also do not prove
which older executable ran; future summaries record the executable SHA-256.

The benchmark now distinguishes an unverified 3D anchor from gameplay. With
`-GameplayMarker <json>`, no gameplay metrics are produced until a dated
verification record names the stage and two distinct captured PNGs. The
driver must inspect actual control response; this reader does not infer it
from draw counts or merely trust an on-screen FPS number. Missing or invalid
verification never falls back to cinematic scores. The standalone regression
script `scripts/tests/bench-gameplay.Tests.ps1` covers marker validity and
the actual report window using synthetic cinematic and gameplay rows.

Progression attempts have captured the boat/packages sequence, but at this
checkpoint no player-controlled boat state or new save is verified. RAM
pressure has ended the attempts before that proof. The title's intro-skip
switch was tried in an isolated copied-save run; it did not prove every
cutscene skipped. No altered scene-rate run should become a performance
baseline: establish a checkpoint, then reload with normal scene behavior.

An upstream fix for the optional soft RAM trimmer was selected for testing:
`aefb42bf8507cc59d840bcf96ab40be4d805d6df`. It backs off empty/reclaim-free
address-space scans. That mode was off in the measured runs, so this defect
is not presented as their diagnosed cause. Any trial of soft trimming must
record the setting, retained headroom and subsequent frame times.

## Loading headroom and streaming follow-up (2026-12-05)

The first soft-trim list used a process-relative zero timestamp as though a
scan had already occurred. The local fix uses an absent timestamp until the
first permitted scan; six scheduling regressions and the diagnostics build
passed. Existing pipeline/quiet-time gates still apply. The later loading
run reclaimed no memory before its RAM guard, so this is not a demonstrated
fix for the reported freezes.

Upstream no-mirror correctness fixes `04a41e3a` and `07ad1ddb` were retained
with provenance. All five landing tests passed, including both discarded-
mirror regressions. The optional mode remains off by default. A copied-save
trial with it enabled stopped below the 2.5 GB free-RAM guard before player
control, as did a trial using five-second allocator retention. Neither is a
verified performance win. Their executable SHA-256 was
`EB3D91D1F18EACC34AC14D1F206313BCF68EF769F8D4F4F2C061F08C27AA5769`.

The allocation census changes the diagnosis: the buffer-span counter is not
reclaimable physical RAM. Near the latter stop it reported 16,599 MiB private,
12,640 MiB working set, and 7,730 MiB of write-combined host-address mappings
(much of which maps the GPU's own memory). File-backed CPU mirrors accounted
for 792 MiB. Large private-byte growth alongside list creation therefore
cannot by itself be attributed to command allocators. Census runs deliberately
inspect the address space and are not scored for frame-time performance.

The next source trial reuses the first two commits of upstream
[PR #605](https://git.gtahub.st/TrustNo1/Darner/pulls/605): bounded scatter
groups and contiguous mapping notifications. The delayed-unmapping third
commit is excluded: it temporarily leaves unmapped addresses readable.
Upstream's measured frame-time gains used all three together, so they do not
prove the effect of these two alone or performance on this laptop. Local
mapping regression and gameplay checks are still required before promotion.

Initial local checks of the batching code: the 200-page scatter regression
passed with `DARNER_SOFT_VIEWS=copies`, `DARNER_SCATTER_GROUPS=1` and
`DARNER_MAP_NOTES_JOINED=1`. The full xmem module in that configuration gave
48 passes, one failure and one ignored benchmark: the protection-preservation
test expects a real host alias, which copied-view mode does not create. The
same test failed at the same `VirtualProtect` assertion with both batching
switches disabled. With native views (`DARNER_SOFT_VIEWS=0`) and both switches
enabled, all 49 checks passed and the benchmark remained ignored. This is
mapping evidence only, not an in-game hitch or FPS result. Commands used the
locked `fast` profile with diagnostics and one test thread.

The next guarded startup used both batching switches and stopped at the
selected 2.5 GB RAM budget before verified gameplay. Passive Windows samples
reached 2,343 MiB available RAM and 17,766 MiB available commit, with no sample
signalling `LowMemoryResourceNotification`. No game crash or FPS improvement
was established. These observations show that the chosen benchmark budget
ended this run; they do not prove that paging is harmless or that the game's
freezes are fixed.

For checkpoint diagnostics the harness now offers explicit
`-MemoryGuard system`: a Windows low-memory warning, less than 1 GB available
RAM, less than 4 GB available commit, less than 4 GB free on a required write
drive, or unavailable readings all stop the owned run. Strict mode remains
the default and retains `-MinFreeRamGB`. The selected mode and reserve appear
in the report; `safety.csv` records the pressure readings. Neither mode changes
frame-time scoring or the requirement for inspected player-control evidence.
The native query is documented by
[Microsoft](https://learn.microsoft.com/en-us/windows/win32/api/memoryapi/nf-memoryapi-querymemoryresourcenotification).
