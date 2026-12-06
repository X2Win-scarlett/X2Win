# Boat control and memory diagnostics, 2026-12-05

This is a checkpoint-preparation experiment, not a passing performance run.
The original save data was copied for the test and was never overwritten.
The run reached the boat mission, and before/after captures verified boat
movement and steering. Package collection was not completed: the final capture
showed a failure state for the collection objective. Saving was disabled during the mission,
and the copied save files did not advance. There is no verified reloadable boat
checkpoint yet. Camera clipping or malformed geometry was also visible, so
correct visuals remain unproven.

Test: `20261205-181722-boat-checkpoint-menu-clean`, RTX 5070 Ti Laptop,
Series S, DLSS performance, 30 FPS cap, frame generation off. Executable
identity is recorded in the run's external summary. Firefox stayed open;
Discord was closed. The system-pressure diagnostic guard remained enabled.
No low-memory signal or crash ended this run; its time limit ended it.

The experiment used the existing opt-in `DARNER_RAM_TRIM=whole`, a 12288 MiB
free-memory trigger and a 16384 MiB working-set trigger. There were 24 cleanup
calls lasting 40 to 2033 ms. **Call duration is not displayed frame duration:**
the calls run on a background thread. In a window from one second before each
call's start to three seconds after its end, the largest logged present gap
was 266.2 ms. The largest gap in the entire run was 10453.5 ms during early
scene progression, outside those call windows. This observational comparison
does not establish causality, including delayed page-fault effects. Removing
cleanup alone is not established as the fix for the freezes.

The interval after the control marker included manual menus, map navigation
and mission failure. Its raw FPS/smoothness telemetry must not be presented
as a controlled gameplay result. `measurement-qualification.json` excludes
the interval; the regenerated summary has no FPS score and cannot pass.
Raw logs, captures, timings and copied data stay outside the repository.

## Benchmark qualification

Control evidence and performance qualification serve different purposes:

- The dated two-frame control marker anchors the run's bounded lifetime.
- Optional `measurement_valid=false` in that marker excludes performance
  scoring without erasing its timestamp or abruptly ending a controlled run.
- A run-local `measurement-qualification.json` can also exclude an interval,
  including after mission failure. Its `measurement_valid` must be a JSON
  boolean. Missing, malformed or unreadable qualification fails closed.
- Legacy runs with no qualification record keep their prior scoring behavior;
  absence of control evidence still cannot produce a gameplay score.

Windows PowerShell regression checks exercise the actual report writer,
including valid gameplay, cinematic exclusion, checkpoint-only control,
mission-failure disqualification, malformed records and unchanged timers.

## Still required

Obtain a real boat checkpoint and reload it, automate the same active route
for both candidates, exclude pauses/menus/failure screens, check geometry,
and compare base FPS plus long frame gaps with frame generation disabled.
Do not promote experimental cleanup or streaming switches to launcher defaults
on the basis of this run. The user requirement remains 30+ real FPS without
freezes or graphical glitches.
