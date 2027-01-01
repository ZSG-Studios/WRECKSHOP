# WS-104 — Reconcile native Full application after drain

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Server
**Next** At MAIN release of credited FullDisplay, reconcile the original native application with the full drained journal and independent review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Startup records native acceptance during the run. Exact reconciliation to the persisted application after recorder drain remains unverified.

## Repair and review

The selected Host submits the owned native verdict once between updates, immediately after the native application returns. Application and recorder closure precede fixture-data drain and the offline readback. The Server review traced the producer in `game/server/live/ordinary_full.rs` and the separate retained-byte review in the Full viewer review.

## Verification

EV84 confirmed a single Full10 acceptance at tick 4349 before a later step-15 failure. On the next eligible, released credited FullDisplay row 5, match native Loaded and application to the original raw request and return digests, the complete drained authority journal, and the independently reviewed five-field Application: `RequestSha256`, `ScenarioSha256`, `Request`, `AuthorityHeader`, and `Event`. Require independent review agreement and the same original throughout. Qualifying persisted result and independent closure: Unknown.

## History

On 2026-12-29 Full10 retained the acceptance before its later failure without a final reconciled application. On 2027-01-01 Server review confirmed the immediate submission and after-drain readback are different steps in the installed flow.
