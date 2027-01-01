# WS-149 — Startup invocation crossed a newly active test hold

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** MAIN and Startup & Selection

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

ST55 started at 11:52:05.976 UTC on 2026-12-29, after the 11:52:02 UTC hold took effect. The earlier preflight checked the prior grant and did not recheck current authority immediately before invoking startup. The operator received the hold after invocation.

## Repair and review

The startup invocation now requires the current hold and release check at the actual start boundary. Warden independently matched the later original run and rehashed its recorded source set. Testing & Validation accepted the closure. A later change to `build/target_cargo.lua` affects reuse of that source pin, so the receipt remains tied to its historical inputs.

## Verification

Windows run `7C55F06F-6185-49F1-86A0-BC8A3312057F` passed `launch-startup` 40/40 with exit 0. Master `C1DF2768` and operator receipt `C9F44CF1` bind that run. The authority check preceded the start request by 251 microseconds. The original post-hold ST55 receipt `8D121D7A` also reported 40/40 but remains the recorded propagation exception.

## History

- 2026-12-29 — Preserved the original start, delayed hold receipt and clean terminal as separate facts.
- 2026-12-31 02:41 UTC — Warden independently verified the refreshed boundary and exact startup result.
- 2026-12-31 — Warden recorded closure and Testing & Validation accepted it.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
