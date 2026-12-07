# Ports worth measuring

The idea: take the best of every fork, but keep only what measures better on this
game, in every part of it. A change that helps one scene can cost another (a pass
left out is pure gain; a cache or a thread is gain on one PC and loss on another).
So every port lands **off by default**, behind its own switch, and is judged by
measurement, not by the fork's claim.

## How each one is judged

- **Scenes**: the opening cutscene, driving in the city, an interior, a loading
  screen to the first frame (`scripts/bench.ps1` scenarios).
- **Numbers**: average fps, 1% low, frame-time spikes (hitches over 50 ms), RAM
  and video memory after 10 minutes, and whether the picture is right (a captured
  frame per scene).
- **Noise**: runs vary about ±20% here. So the switch is flipped **inside one run**
  where the engine allows it (`VICTORY_AB=<switch>`, diagnostics builds: on and
  off in turns, the same scenes for both), and otherwise 3 runs each way.
- **Kept** only if it is no worse in any scene and better in at least one, or it
  fixes the picture at no measurable cost.

## AMD engine (X2Win, crates/victory-*)

| # | Port | From | Kind | Expected | Status |
|---|---|---|---|---|---|
| 1 | `VICTORY_RAYMISS_SKIP=1` floor grain | Darner / hotscarlett | picture + GPU | two passes less: small gain wherever reflections show | ported, off |
| 2 | `VICTORY_AMBIENT_ALPHA=1` specks | El1xr / hotscarlett | picture | none (one small pass, only with the stand-in) | ported, off |
| 3 | `VICTORY_UNORDERED_NOW_KB=1024` black ground | Darner / hotscarlett | picture | none (copies of tables under 1 MiB) | ported, off |
| 4 | `VICTORY_PRELUDE_RECHECK=1` cutscene faces | Darner / hotscarlett | picture | none (one lookup per first upload) | ported, off |
| 5 | vesper v0.9.2: barrier coalescing, xmem contiguous page runs, O(1) clean cache, lazy section splits | vesper | CPU + GPU | +28% average and fewer hitches claimed on an RX 9070 XT; on this CPU-bound laptop the CPU parts matter most | to port |
| 6 | SandBar shader passes: bounded finiteness, waterfall loop collapse, bitcast peeling | SandBar | shader speed | small GPU gain in heavy shaders; shaders are translated again once | to port |
| 7 | SandBar translators on the fast cores (`VICTORY_LISTS_SPILL`) | SandBar | CPU | gain on hybrid CPUs while recording; maybe none on others | to port |
| 8 | SandBar trims on their own thread, slot eviction back-off | SandBar | hitches | fewer spikes under memory pressure | to port |
| 9 | HITMAN-V7 copies between compressed format families through a buffer | HITMAN-V7 | crash fix | none | to port |

## NVIDIA engine (Darner)

| # | Port | From | Expected | Status |
|---|---|---|---|---|
| 1 | Our 33 patches on upstream 8f2b058b (445 commits newer: CNF's `CORES`, `RECORD_THREADS`, `COMPUTE_QUEUE`, `WC_ON_DEMAND`, `TEX_DISCARD`, `TEXHEAP`, `RDNA_FLOAT` neutral) | upstream Darner | the biggest single step; each CNF switch measured on its own after | **measured 2026-12-07, a tie**: 3 runs each, alternating, same save and walk (RTX 5070 Ti laptop, Series S, DLSS performance): 21.0 vs 21.9 fps, p99 121.5 vs 126.3 ms, 4.6 vs 5.5 pauses (over 150 ms) and 46 vs 47 hitches a minute; the runs of one engine differ more than the two engines (draws per frame follow where the walk ends). Taken for upstream's fixes (prompts follow the bindings, driving keys by seat) |
| 1b | larp's set, all on in larp, off in Darner: `DSTORAGE_CACHE`, `RECORD_THREADS=8`, `COMPUTE_QUEUE`, `SHARED_ALLOCATORS`, `LIST_REUSE`, `TEXHEAP` (docs/larp-port.md upstream) | larp / CNF | the pauses are the title's own thread late to submit (a 185 ms frame: first submission at +160 ms, our side and the card done in 25 ms), so title CPU and streaming are the target | **measured 2026-12-07**: 3 runs each, alternating: 27.3 vs 20.4 fps mean; at equal draws +20-30% (4500-7000 draws 24.3/26.0 vs 20.3-20.6 fps), preparing 23 vs 29 ms, picture right. But pause storms in 2 of 4 runs with the set (21-27 pauses a minute, 145-161 hitches; without it 2.3-7.3 and 35-37), and a run with none at all (L4: 0 pauses, p99 50 ms). Being split: the set without 8 record threads, without the DirectStorage cache, without the texture heap |
| 1c | `DARNER_RESIDENCY_PRIORITY=1` (already in Darner, off): render targets, depth and shader-written memory kept on the card first | larp #1450 (larp gives four tiers and makes it default; Darner's is the high tier only) | fewer stalls when video memory runs out; Darner keeps it off because a 16 GB RAM laptop lost its device with it on | to measure, watching RAM and video memory |
| 1d | Leave out host lists with no work for the card (no draw, dispatch, copy, clear, barrier, query or wait) | ReVictory-RDNA3 f4643bd (+6.5% average fps, every on-run above every off-run, RX 7900 XTX) | less queue time between lists (2.1 ms a frame there); smaller here, where the title's thread is the limit | to port: Darner's `Host::submit` sends every list and has no `must_run` marks yet, so title barriers, queries and waits must be marked first. Harder than in ReVictory: Darner records the title's barriers straight into the D3D12 list (`list.rs` `barrier` via `barstat::rb`), which `HostList::untouched` does not see, so every direct write needs a mark; later, after the CPU-side freezes |
| 2 | `RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES` in ray queries | CNF-Larp (milesahead) | +18% median claimed, but only with ray tracing on; Darner builds procedural shapes, so it could hide some: needs a picture check | to try with RT on |

## The pause storms (NVIDIA engine, 2026-12-07)

Some runs have 10-27 pauses (over 150 ms) a minute, others 0-7, **with or without any switch, and standing still** (no switches, same spot: 21.6 one run, 0.5 the next). So they are not larp's switches. What the storm runs' logs have that calm ones lack: `waited for flights` with up to 17 ms a frame waiting for lists in the air (250 lines against 9), and many more `memory now` lines. On this laptop (32 GB RAM) the engine commits about 20 GB, Windows' commit charge is about 44.7 GB (12.7 GB past the RAM) and the card keeps 3.4 GB in the PC's memory: the lead is the card or the title waiting on memory Windows paged out. Next: the sampling profiler in a storm run, and the engine's memory per kind (`cardledger`).

**Found (diagnostics timelines, 30 frames at ten times in two standing runs):** not paging (hard faults per second do not line up with slow frames), but the title's `XMemMapPhysicalPages`: 2 to 4.5 ms a call on the title's thread. The run that stormed (8.3 pauses a minute) had 26-91 calls (71-242 ms) in most 30-frame windows; the calm one (0.5 a minute) 1-9 calls in all but one. Across the slow frames of both, those calls were the largest cause (1.3 s), before the submitting thread's sweep (0.4 s) and threads woken but not running (0.3 s). Each call unmaps and maps Windows views (upstream: 45 us a map, 110 us an unmap for the TLB shootdown) under the views' lock. Being measured: `DARNER_SOFT_VIEWS=1` and `=pool` (views kept in the books until the title's CPU touches them) on larp's set, with the streaming log's M line splitting lock waits from system calls.

**Soft views rejected (3 runs each, standing, larp's set):** pauses a minute 1.3/3.3/5.0 without, 0.5/15.0/44.5 with `DARNER_SOFT_VIEWS=1`, 35.3/6.5/51.3 with `=pool`. Across all nine runs pauses follow the time in the title's mapping calls (31 s: 0.5 a minute; 160 s: 44.5), with the call count the same (about 590,000 a run): the calls cost 3 to 5 times more in some runs. Upstream's note on `DARNER_MAP_THREADS`: mapping waits for the address-space lock that every protection change of a view takes too, and our guards make 100,000 of those a second (0.2 to 4 ms a page). Next: `DARNER_MEM_CALLS=1` for which of our calls hold it.

**Release build, same storms; `DARNER_XMEM_NEXT_FIT` not taken (3 runs each, standing, 240 s, 2026-12-07):** the release engine (no census, no memory-map walks) storms too, so the storms are not the diagnostics build's. Fps / pauses a minute: none 25.7/8.0, 23.4/19.6, 22.1/8.3; larp's set 26.3/19.3, 30.5/4.3 (its first run stuck at boot); larp's set with `DARNER_XMEM_NEXT_FIT=1` (the title's reservation walk starts at the window's last first free region instead of its bottom) 23.2/22.8, 31.2/15.0, 24.9/16.0. Means: 12.0, 11.8 and 17.9 pauses a minute; no gain from next fit, left off. Some runs overlapped the player pressing keys. 

**Range lock and a longer guard rest not taken (release, standing, 240 s, 3 runs each, interleaved, 2026-12-07; the F1 menu's file applied, with `DARNER_PAINTED_EVERY=4`):** fps / pauses a minute: larp's set 26.6/4.3, 27.4/0.0; with `DARNER_RANGE_LOCK=1` 23.2/4.7, 26.2/1.0, 30.4/0.8; with `DARNER_GUARD_REST=50000` (blocks the title just wrote stay unguarded 50 ms, not 3) 22.8/24.9, 25.8/7.2, 26.2/1.3. Range lock is level with the set alone (2.2 against 2.2 pauses a minute); the longer rest is worse (11.1), the only storm in the batch. The whole batch was calmer than the one before (12 a minute), with nothing else changed but the menu file: the storms come and go between batches as between runs.

**Scatter groups taken for play (release, standing, 240 s, 3 runs each, interleaved, 2026-12-07):** `DARNER_SCATTER_GROUPS=1` with `DARNER_MAP_NOTES_JOINED=1` (the title's scatter calls change their pages 64 at a time under the locks, the system calls side by side, the GPU side told once a run of pages) against larp's set alone: pauses a minute 0.5/1.0/0.8 against 8.0/2.0/7.0, longest gap 156/163/202 ms against 261/220/315, in every pair. The cost: fps 23.4/24.2/23.4 against 25.6/28.5/26.3 (about 12% fewer) and hitches (over 50 ms) 51/53/66 against 43/8/21 a minute: the long stops become more short ones. Set in the play settings file (`engines/darner/darner-settings.txt`) for the player's game; still off by default in the engines. Next: why grouped mapping costs frame rate (the groups hold the mapping lock while the frames wait for it, xmem.rs on `DARNER_MAP_THREADS`), and a smaller group.

**Smaller groups worse (`DARNER_SCATTER_GROUP=16` against the default 64, 3 runs each after a warm-up, 2026-12-07):** pauses a minute 17.0/1.8/7.8 against 1.5/0.0/9.1, fps 23.2/25.0/24.4 against 25.9/26.8/22.6. 64 stays. The third run of 64 (9.1 a minute) shows scatter groups make storms rarer, not gone.

**`DARNER_MAP_ONCE=1` on top of scatter groups: no clear change (3 runs each, one more for a run the RAM guard stopped, 2026-12-07):** pauses a minute 0.8/5.8/2.5 against 10.5/4.3/0.3, fps 26.5/23.7/23.9 against 23.0/21.4/26.3, hitches 7/74/90 against 117/41/6. Means 3.0 against 5.0 pauses a minute, inside the spread of either. Left off. With runs this far apart (0.3 to 10.5 in one setup), 240 s runs resolve only changes of about 3x; the next ones run 600 s.

Also on the list: larp-amd (iceboerg00, portwatch 29.5 fps on its testers' PCs, AMD) and
ReVictory-RDNA3 (VGLALALA, 20.8 fps, AMD), for the AMD engine; ideas only where the same change
is in a source still up.

Not taken: code from forks taken down for legal reasons (only ideas, and only
where the same change is in a fork still up, such as Darner).
