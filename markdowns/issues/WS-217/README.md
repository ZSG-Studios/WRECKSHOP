# WS-217 — Release closed-link attempt slots

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server, with Daybreak review

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Closed links kept attempt slots allocated for the Host’s lifetime. The review also identified separate lifetime admission and distinct-player limits that constrain long-running servers.

## Repair and review

The [server link handling](../../../game/server/authority/edges.rs) frees attempt slots on link closure. Daybreak accepted the scoped code change and Server agreed to retain the separate Stage 1 limits. Networking accepted the [dedicated server documentation](../../plan/packages.md#dedicated-server-operation).

## Verification

The recorded `closed-links-free-their-attempt-slots` case passed (digest prefix `BE864333`) against `edges.rs` digest prefix `C5AFA4A0`. The saved operational documentation was independently checked at `F4F605E68F520425D0D5C1AEC4836219CB92E69B5F4C841EC3CE63FC1432E000`. The Stage 1 limits of 4,096 successful admissions and 64 distinct players remain. Long-lived hosting and late handshake behavior have separate proof.

## History

2026-12-31 — The scoped slot-reuse case passed. MAIN approved closure once Server agreement and Networking review of the saved limits were in place.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
