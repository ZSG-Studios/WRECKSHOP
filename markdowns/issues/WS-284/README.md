# WS-284 — Remove the unused trial harness wrapper

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Integrated pending offline verification

**Owner** Tooling & Builds

**Next** Complete J17 source review, then obtain MAIN release for focused harness proof and requalify the affected role receipts.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The C22 cleanup audit on main `eb71d7399093866ad031a41db1519c8a158bf0cc` found that `with_trial_harness` had no tracked caller. The trial runner already uses the shared harness and sidecar functions directly. The unused wrapper duplicated the artifact-binding handoff and could imply that a separate trial path was still supported.

## Repair and review

Tooling & Builds removed only the unused export and its two-line comment from [private_files.lua](../../../tools/pipeline/domains/build/private_files.lua). The SHA-256 changed from `F4344FCC63CA0AC9F56B89BA3290258C753F65CF9522461FB2AFBAF1F24F5418` to `F553AD0E8A9855DDA7F4C44E1CBFEF7A33DACF456A93FB119EE3DEC4D5B8988A`. The owner verified the single old reference, all six existing calls to the shared helpers, and the exact inverse of the deletion. J17 independent review is pending.

## Verification

The source removal is installed and read back. The unchanged shared helpers still perform checkout, Cargo artifact, source-pin and sidecar verification. Because the edited file is itself a role and helper fingerprint input, earlier ordinary, trial and compact receipts need requalification before reuse. Focused harness proof and final Windows verification await MAIN release.

## History

2027-01-01 UTC. C22 established the unused wrapper by tracing the current Cargo and trial callers. The subsequent single-file cleanup removed it and preserved the shared implementation. No test result or closure was recorded.
