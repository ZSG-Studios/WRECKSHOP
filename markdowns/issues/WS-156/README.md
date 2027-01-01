# WS-156 — Enable JSON support for the Windows client feature

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Dependencies and Engine

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The Windows client-only build in EN79 failed with Rust E0433 at the startup JSON reader. The client feature omitted the optional Windows `serde_json` dependency, so the attempt published no client.

## Repair and review

Dependencies added the existing dependency to the client feature in [game/Cargo.toml](../../../game/Cargo.toml). The exact reviewed manifest revision was `8EE89B40`; the lockfile was unchanged. Engine Suites reviewed the change and the published client. Reproducibility verified the package.

## Verification

EN80 produced the matching client pair `17BC9FF0`. The later ordinary Freeze 1 Windows client-only build returned zero and drained both streams. Terminal `8DB204EA`, published client receipt `AA8ED94C`, with six of six role receipts independently matched. Warden recorded the build closure with the condition to reopen if the changed runner failed in the E rerun. The E register handback retained this closure. An independently identified E runner terminal for this issue is unknown. The four live outcomes remain under WS-002, WS-003, WS-144 and WS-146.

## History

- 2026-12-29 · EN79 failed at 13:21 UTC. Dependencies enabled the feature and Engine published the corrected client.
- 2026-12-30 · Ordinary paired publication provided additional Windows client evidence.
- 2026-12-31 · Warden closed the build issue using the Freeze 1 original and carried the closure into the E register.

## Related records

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
