# WS-187 — Validate the full Cargo setup input set before writes

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds and Toolchains

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

Portable setup could install tools or populate earlier Cargo inputs before discovering a missing later manifest or lockfile.

## Repair and review

The public setup path validates configuration before constructing the build environment. Installation rechecks all seven manifest and lockfile pairs under its lock before install or fetch. Existing locked/offline and per-fetch checks remain. Packaging independently reviewed the real dispatcher fixture for malformed Cargo population input and missing final manifest and lockfile.

## Verification

The ordinary Windows offline control `build-target/install-keeps-old-on-failure` passed 1/1. Master `96556BBF`, selection `F96D6C7B` and case `6ECEEA36` agree. All three inputs refused before environment resolution, left sentinel bytes intact and created no generated roots. The empty-cache and ordinary offline setup obligations belong to WS-163 and WS-164.

## History

2026-12-30 — Packaging checked all 15 original input pins and the refusal paths. Warden recorded closure after MAIN released the register. Earlier setup fetches retain their historical scope.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
