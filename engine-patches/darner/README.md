# Reproducible Darner source fixes

Setup fetches exact base `f3840d73d3504c30218debfbc8795b9225447317` from
the maintained Darner source or its mirror, then applies the mail patches in
`manifest.json` **only in a fresh staging checkout**. The `.txt` extension follows
this repository's text-only asset policy. Original commit IDs, authors and
upstream cherry-pick references remain in the patches.

`manifest.json` pins each file's SHA-256 and the resulting Git source tree
`69b49408dd0699ae3f97d091e93c281688e5f2c1`. A different source base, edited
checkout, corrupt patch or mismatching result fails verification. The staged
engine is published to `engines/darner` only after this check. Existing user
engine installations are kept intact.

The recipe includes driving bindings, reduced warm-up pressure, corrected
benchmark startup/telemetry, allocation-free shader-key hashing, batched
scatter invalidation, streamed texture alias invalidation and held interaction
stick support, bounded soft-trim scan retries and verified-gameplay scoring.
It also accepts scripted Space input and uses UTC for gameplay-window timing.
Once the existing safety gates allow scanning, the first list is no longer
delayed by a process clock starting at zero.
The optional no-mirror path also avoids comparisons against discarded CPU copies.
That mode remains off by default and its gameplay memory savings are unverified.
It also preserves the opt-in bounded scatter/mapping-notification experiments,
strict versus system-pressure diagnostic guards, delayed startup menu input,
and exclusion of checkpoint-only or failed trials from performance scoring.
Experimental streaming switches remain off by default; the recipe does not
import delayed unmapping. Queued diagnostic capture also retains its readback
copy and reports submission versus image-save timings; that experimental
option remains off by default. The source recipe is recorded at `2c96a470`;
it is not a promise of a completed, stutter-free gameplay test.

Build/test outputs, game saves, captures, caches and executables are excluded.
These source modifications retain Darner's GPL-3.0-or-later terms.

The opt-in CNF-derived alias-pool experiment (`DARNER_ALIAS_ON_CARD=1`)
is included but disabled by default. Its production module passed an isolated
Windows page-commit/fault test, including untouched neighbours; gameplay
performance and visual correctness remain unverified. Upstream provenance:
`290430956a781a8521340d33f11494aa0a172151`.

Diagnostic A/B runs may compare `DARNER_RANGE_LOCK` within one running
scene. Both lock kinds remain held by writers; a transition test, six range-lock
tests and the A/B phase test passed. This does not enable range locking in
normal launches or establish an FPS improvement.

Resource-retirement batching (`DARNER_RETIRE_BATCH=1`) is an off-by-default
performance experiment. It publishes a descriptor batch under one shard lock
and retains the maximum sampled deadline without reducing the existing lag.
Eleven retirement tests and two descriptor-release tests passed. A local
on-foot comparison measured 43.588 ms off versus 42.994 ms on, but no consistent
tail-latency improvement; this is not a freeze fix and remains disabled.

Diagnostic phases can also compare the existing `DARNER_FAST_PUBLISH` path
against locked publication. Both modes maintain the same clean/held mirrors;
normal launches retain the existing off-by-default setting. This enables
measurement, not a claim of improved game performance. The benchmark also
tolerates a disappearing launcher during a private-memory sample while
retaining its separate system-memory and disk safety guards.
In one local on-foot A/B run, comparable phases measured 38.971 ms off versus
38.867 ms on; mean phase p99 was worse when enabled. This is not a useful
freeze fix and the normal profile remains unchanged. Ten concurrent watcher
tests passed with the fast path enabled. The broader watcher suite had an
intermittent reservation-journal test failure in both enabled and disabled
runs; it passed alone in both modes. No full-workspace pass is claimed.
