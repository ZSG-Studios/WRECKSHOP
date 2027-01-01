# WS-192 — Accept the Cargo-selected simulator harness

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Networking

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The Windows simulator selection stopped at `unit-identity-and-empty` with 0 of 12 cases. Cargo emitted the test harness under `build/<package>/<unit>/out`, outside the runner’s expected dependency directory.

## Repair and review

Networking updated the artifact matcher in `tools/pipeline/domains/gameplay/simulation/native.lua` to accept the exact nested Cargo layout and check that the directory unit and executable suffix agree. The existing dependency-directory route and separate CLI checks were retained. Engine independently reviewed `20001806` with simulator fixture `7265C297` and descriptor `56CC0E04`. Addons prepared the focused proof.

## Verification

Run `42BF0DF0-04BD-42C2-8537-4DBAC3F5DF95` passed 12/12 in order with native and wrapper exit 0. Master `B8BFEEE7`, selection `11BEF86F`. Engine independently joined the compiled and executed harness `3A9F435B` and CLI `BB78DDDD`, four Rust tests, and eleven layout controls (four accepts, seven refusals). Voice independently matched all 190 recorded input hashes.

## History

- 2026-12-30. Retained the original 0/12 selection `7925BD00` and the 183 preceding passes as separate evidence. Warden closed the simulator finding at 16:38 UTC.
