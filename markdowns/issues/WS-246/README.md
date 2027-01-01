# WS-246 — Upstream patch tests lack a registered route

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The Lightyear and Bevy Replicon patch tests did not appear in a registered WRECKSHOP suite. The project needed either registration or a reviewed decision about how to exercise them.

## Repair and review

Engine documented the tests as upstream-only in [Upstream source](../../upstreams.md) and [Delivery](../../plan/delivery.md), consistent with retirement of routine upstream suites in `75ac6fe2`. The affected tests covered Lightyear passive timing and clock behavior and Replicon writer conflicts. Networking accepted the written disposition, and MAIN approved closure on that basis.

## Verification

The accepted upstream guide was `0F3E710562FE590A3C0C96A93BBC9D6EA3747C2B92C7C9F6DFE1066A2FA9FEBB`. No test execution was part of this closure. Registered peer-timing cases cover the game's use of Lightyear values. Direct Lightyear arithmetic and the Replicon conflict check remain upstream coverage. Review the upstream tests if a game system mutably accesses a replicated component or writes it in PostUpdate without the required send order. Separate change-specific upstream proof and [WS-253](../WS-253/README.md) or [WS-254](../WS-254/README.md) evidence retain their own scope.

## History

- 2026-12-31. MAIN closed the registration decision after Networking's document review. The 30 December upstream runs were stale for the then-pending freeze. The review also called for naming `writer_without_priority_still_conflicts`, which the guide now names.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
