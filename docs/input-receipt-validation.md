# Benchmark input receipt

`DARNER_INPUT_TRACE=1` logs changed controller readings when published to
GameInput history and when the title requests their gamepad state. It is off
by default and does not record typed keyboard text. Repeated reads of the
same sequence are suppressed; historical reads can still appear.

`scripts/bench-input.ps1` matches both phases by device, sequence, native
timestamp and controller values. It checks a commanded press and a subsequent
neutral release, including the requested hold duration. Published state alone,
a different device, a stale reading or malformed telemetry cannot prove receipt.
Receipt does not prove movement: visual player-control evidence is still
required before a gameplay benchmark may be scored.

Validation: 109 GameInput checks passed with 3 ignored, using the locked fast
profile and GPU diagnostics. The 17 synthetic receipt checks passed in both
Windows PowerShell 5.1 and PowerShell 7, including decimal-comma locale handling.
The diagnostic executable built successfully. Early live startup logs show
matching publication and consumption records. Active driving, combat, indoor
and chase routes have not yet been validated with this trace.

The user's later save was copied to a separate checkpoint folder and every
one of its 56 files was verified by SHA-256. Test runs copy that checkpoint
again; no benchmark writes to the original save or its backup. All logs,
captures, manifests and save copies remain outside the source repository.
