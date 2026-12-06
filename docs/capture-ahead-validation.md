# Diagnostic capture waits

The checkpoint-preparation run on 2026-12-05 had a 10453.5 ms present gap
ending 2.0 ms after frame 6072 was saved. The second-largest gap, 3468.4 ms,
ended 1.2 ms after frame 3084 was saved. Other gaps had no nearby capture.
These are correlations, not proof that all freezes come from screenshots.
The run was excluded from performance scoring because it included menus and
mission failure. No screenshots or game data are stored in this repository.

The diagnostic present path normally waits for its capture list and saves
the PNG synchronously. Its existing opt-in `DARNER_CAPTURE_AHEAD=1` had a
separate defect: it disabled `read_now`, but `read_now` also gated recording
the readback copy. An ordinary requested capture could therefore disappear
instead of going to the existing asynchronous saver.

The fix samples `capture::wanted` once, records a requested readback whether
or not it needs an immediate wait, and leaves listed diagnostic frames
synchronous. The existing saver retains the readback buffer and waits for
the submission to finish before mapping it. Title-requested screenshots keep
their existing path. The option remains off by default.

Two diagnostic timings separate submission/execution time from mapping,
encoding and writing the PNG. For a queued capture, the submission timing
does not measure total GPU completion latency; the saver waits separately.
The `diag` build passed. Capture unit checks passed (4 passed, 1 ignored;
the ignored case requires a specific GPU render-target format).

## Hardware trial

`20261205-190946-capture-ahead-boat-check`, RTX 5070 Ti Laptop, same isolated
Series S profile, DLSS performance, 30 FPS cap and frame generation off:

- 63 capture submissions were queued and all 63 finished saving; none was
  pending at shutdown. The menu driver subsequently removed 19 repeated
  menu captures, leaving 44 PNGs.
- Submission calls averaged 0.527 ms, maximum 4.915 ms. Mapping, encoding
  and saving on the saver thread took up to 71.125 ms. These are different
  phases, not measurements of total capture latency or overall frame time.
- Inspected images showed the office scene and the later boat/HUD scene.
  This establishes that queued capture still produces scene images, not
  pixel equivalence with the synchronous path or overall visual correctness.
- Minimum sampled available RAM was 2133 MiB; no Windows low-memory signal
  or device-loss/crash report was observed. The progression timeout ended
  the trial because no control marker was published.
- The largest present gap remained 4208.1 ms during early scene progression.
  The input route differed from the earlier trial, so comparing the two
  largest gaps is not a controlled A/B performance result. Allocation and
  work before the timed submission call are not included in that timing.

The performance interval is explicitly excluded. Scripted inputs did not
clearly establish player control; boat motion alone could be autonomous.
Package collection and a reloadable boat checkpoint remain unverified.
This fix restores an existing experimental capture feature. It is not a
claim that the game's freezes are fixed, and does not change normal defaults.
