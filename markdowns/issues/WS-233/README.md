# WS-233 — Keep partial frame timing rows on early exit

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Rendering & UI

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

An early exit before the requested measurement window could discard frame timing rows. A failure writing one table could also keep the other tables from being written.

## Repair and review

The frame probe retains collected rows and writes them on early shutdown with a distinct incomplete marker and filename. The shutdown path waits for an in-progress write, and each table is written independently. Completed windows keep their existing table names. Addons & Experiences accepted the repair.

## Verification

Verification `071E092D` passed `early-exit-keeps-partial-rows-marked-incomplete` and `reached-window-keeps-full-table-names`. The reviewed frame-probe source was identified by `A89E839F`. These controls prove file handling for partial and complete windows, without qualifying frame cadence or physical presentation.

## History

- 2026-12-31 — Warden recorded closure after the two frame-probe cases and independent review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
