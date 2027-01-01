# WS-207 — Copy Cargo configuration into the startup fixture

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing Infrastructure

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

P1G9R1-W C84FB1E4 failed receipt-refused-startup 2ACAE0CC, master 7F0A0515. The isolated source lacked .cargo/config.toml before the intended failed receipt. Layout committed 20/20 while discovery committed none of its 44 earlier observations.

## Repair and review

Sandbox 63A02B2E copied the Cargo configuration into the startup fixture. This was distinct from the world manifest copy in WS-200. Testing & Validation subsequently accepted Warden’s closure.

## Verification

P1G10-W 24D4EC91 completed 301/301 with refused-startup 9B348BFD, master A27F61CA, aggregate 23C1DB6B and operator 96CAE0C3. At rehash only build/target_cargo.lua differed among 1,628 recorded sources. The run establishes the recorded input version only.

## History

2026-12-31 — Warden initially recorded review pending. Testing & Validation accepted the closure later that day. Preserve the original failure. Before relying on changed Cargo handling, recheck the affected startup refusal against its actual inputs.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md) · [WS-200](../WS-200/README.md)
