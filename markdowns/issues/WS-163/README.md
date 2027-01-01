# WS-163 — Verify first download in an empty Windows setup root

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds, with MAIN admission and Packaging review

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The isolated setup lifecycle forced offline operation. That supported cached setup, but could not prove the first-download outcome from an empty cache.

## Repair and review

The cold-root bootstrap was qualified as a separate Windows setup route. Existing selected-slot offline limits remained in force. The Windows layout suite supplied cold-root selection and refusal controls.

## Verification

The ordinary isolated first-download setup completed with exit 0. Packaging independently accepted the run and Warden matched the original plan `379C437B`, verification `DB14DE71` and terminal `DE1FE47F`. The run verified 21 archives, installed 17 tools and preserved 40 primary sentinels. Isolated Cargo registry and Git stores were absent. Isolated worker execution remained separate under WS-186.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## History

- 2026-12-30 — Selection and refusal controls passed at 15:58 UTC. First-download verification was still outstanding.
- 2026-12-30 — Ordinary setup completed at 16:21 UTC. Warden recorded closure at 16:27 UTC.
