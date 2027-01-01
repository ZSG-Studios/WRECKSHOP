# WS-177 — Check managed packer and discovery source freshness

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure; Native Guests

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The freshness and predispatch source closure did not fully bind managed Cargo workspace inputs. An original verification attempt stopped before dispatch. Earlier collector and Discovery evidence alone left the managed packer suite and selected timeout coverage outstanding.

## Repair and review

The managed cache, build and packer were updated to attest actual Cargo workspace member manifests. Predispatch collection and change-watch paths were reviewed separately. Native Guests integrated its assigned source closure changes (including freshness `01A7D64A` and packer `59422258`), while Test Infrastructure retained the collector and fixture inputs.

## Verification

Warden joined ordinary Discovery `A3E2D856` and the selected guest-timeout rerun `5D83203B` for 95/95 case identities. The separate Windows managed packer suite `2B74BE47` passed 32/32. MAIN accepted the matching producer and consumer coverage. A later finding about three copied-tree Discovery cases concerned a separate source-pin gap; it preserved the original behavior and packer results. Trigger for recheck: changed workspace manifests, watcher or packer inputs require the affected exact controls on matching bytes.

## History

- 2026-12-30 — The predispatch failure was retained and partial source proof held open pending the packer and timeout verdicts.
- 2026-12-31 — Warden confirmed the Discovery split and full packer pass and recorded historical closure.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. A3E2D856 finished at 00:08:55 UTC and 5D83203B at 00:27:48 UTC. The saved B8CFF8A0 register excluded this issue by the 00:48:59 UTC readback. These records bound the verified closure to 2027-01-01 UTC.
