# Reproducible Darner source fixes

Setup fetches exact base `f3840d73d3504c30218debfbc8795b9225447317` from
the maintained Darner source or its mirror, then applies these ten mail
patches **only in a fresh staging checkout**. The `.txt` extension follows
this repository's text-only asset policy. Original commit IDs, authors and
upstream cherry-pick references remain in the patches.

`manifest.json` pins each file's SHA-256 and the resulting Git source tree
`b6ba921969ec2413fe855cd34e5ddeefe559a9e5`. A different source base, edited
checkout, corrupt patch or mismatching result fails verification. The staged
engine is published to `engines/darner` only after this check. Existing user
engine installations are kept intact.

The recipe includes driving bindings, reduced warm-up pressure, corrected
benchmark startup/telemetry, allocation-free shader-key hashing, batched
scatter invalidation, streamed texture alias invalidation and held interaction
stick support. It reproduces the source compiled locally at `67b187f8`;
it is not a promise of a completed, stutter-free gameplay test.

Build/test outputs, game saves, captures, caches and executables are excluded.
These source modifications retain Darner's GPL-3.0-or-later terms.
