# WS-228 — Preserve the issuer’s original stop cause

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

An issuer could stop early and report a generic cleanup failure to the caller, obscuring what actually went wrong. A refused FullDisplay step also needed a specific diagnostic.

## Repair and review

The issuer records the original stop cause and returns it through finalization. If cleanup also fails, the final result retains both causes. A refused FullDisplay step logs its cause once. Networking returned the earlier revision because it could lose the cleanup error, then accepted the corrected issuer (`EB90759D`) and paired-error case (`9FF667D5`). Networking separately accepted the display-log case (`C8B21DC4`).

## Verification

The ordinary server suite `91F93997-BDA9-4A88-8098-27AA2674CD8E` passed 188/188 (result `2F9580B5`). The three credited cases cover an issuer’s stop cause, refused cleanup after a stop, and the exact FullDisplay refusal. All 512 recorded inputs matched at closure. This evidence covers diagnostics and finalization, without claiming a successful FullDisplay session.

## History

- 2026-12-31 — The corrected review superseded the earlier return. Warden recorded MAIN’s closure from the three cases and matching source pins.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
