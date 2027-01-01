# WS-244 — Incompatible client lacks matching build custody

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The incompatible client predated the Windows `serde_json` fix and lacked a build receipt. The Protocol run could therefore select it alongside a Host built from newer inputs.

## Repair and review

Engine republished the Host, ordinary client and incompatible client on one Windows x64 source and role-input set. Shared independently matched 24 files in dossier `8477EE069F474184C82F08893AD67A2F4528B8CBEF740249EBD70161205A46A6`, bound to revision `ab733dc0`, source `D4B0F8BF` and common role inputs `2F104A8E`.

## Verification

The E1 Host `D9FE54D9`, E2 ordinary client `E8EE8D77` and E3 incompatible client `E790C163` each exited zero, drained both streams and left no scoped descendants. NormalBefore, Mismatch and NormalAfter tied the same ordinary client bytes and receipt around the distinct incompatible client, with schemas 1/2/1. This closes offline build and pair custody. A later Protocol run still needs exact current artifact bindings, compatible admission and a recorded live mismatch refusal. Changed bound inputs require revalidation of the affected role pair.

## History

- 2026-12-31. The earlier checkoff covered offline artifact identities only. The B-only mismatch release `2E95AAF0` was never released and could not close the final-snapshot requirement. The B and H originals were retained.
- 2027-01-01. Shared accepted the E dossier at 09:15 UTC. MAIN accepted closure at 09:38 UTC on the final E evidence.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
