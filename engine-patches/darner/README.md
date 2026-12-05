# Reproducible Darner source fixes

Setup fetches exact base `f3840d73d3504c30218debfbc8795b9225447317` from
the maintained Darner source or its mirror, then applies these sixteen mail
patches **only in a fresh staging checkout**. The `.txt` extension follows
this repository's text-only asset policy. Original commit IDs, authors and
upstream cherry-pick references remain in the patches.

`manifest.json` pins each file's SHA-256 and the resulting Git source tree
`aa98a7abf807b00db5ad962f292fbe127f7c5e3a`. A different source base, edited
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
The source recipe is recorded at `bfeff06b`;
it is not a promise of a completed, stutter-free gameplay test.

Build/test outputs, game saves, captures, caches and executables are excluded.
These source modifications retain Darner's GPL-3.0-or-later terms.
