# Reproducible Darner source fixes

Setup fetches exact base `f3840d73d3504c30218debfbc8795b9225447317` from
the maintained Darner source or its mirror, then applies these twenty-five mail
patches **only in a fresh staging checkout**. The `.txt` extension follows
this repository's text-only asset policy. Original commit IDs, authors and
upstream cherry-pick references remain in the patches.

`manifest.json` pins each file's SHA-256 and the resulting Git source tree
`476bec67d7b0af6d5c4933d4a78ef7ad31ee80d6`. A different source base, edited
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
option remains off by default. The source recipe is recorded at `747913da`;
it is not a promise of a completed, stutter-free gameplay test.

Build/test outputs, game saves, captures, caches and executables are excluded.
These source modifications retain Darner's GPL-3.0-or-later terms.
