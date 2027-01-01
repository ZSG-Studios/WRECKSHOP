# WS-206 — Exercise real Windows directory links and restore fixtures

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Build and Startup

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Four build-target cases and linked-package depended on unreliable Windows directory-link creation and cleanup. Earlier failures B5ED0F4E and 092F9059 and junction diagnostic C7C3B68A documented the shared primitive. A permissions cause is Unknown.

## Repair and review

The Windows fixture 5FA9D1A3 creates a junction and checks its target after creation and before removal with the same reader. Package checks A2ED2C18 verify bytes through the link and propagate cleanup errors. Daybreak supplied the narrow provider. QA Evidence checked the original receipts against the executed assertions.

## Verification

Run 1B10050D passed record-link 70D82B85, compile-linked-toolchain BC356257, compile-linked-linker 3014FB58 and install-replaces-unrecorded D997EC42. Startup BE8F584A passed 40/40, master FA5D0B06, linked-package 04E500DD. Client exit 1 with the intended link refusal and terminal 25974EBD distinguished rejection from setup failure. The plain directory was restored with original bytes. Target checks were asserted, not separately logged.

## History

2026-12-31 — The startup pass superseded the earlier missing result. MAIN approved Warden’s grouped closure conditional on the changed runner working in the E rerun. Separate E confirmation in that disposition is Unknown. Reopen on runner failure. Recheck affected fixtures after link or cleanup changes. WS-170 remains separate.

2027-01-01 — Later ordinary reconciliation on 48308d0c matched fresh results for all four build-target cases in 587B8D19 and linked-package in DA753733. These are separate F results.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
