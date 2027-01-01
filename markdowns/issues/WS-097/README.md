# WS-097 — Verify Full trace normalization

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Awaiting prerequisite

**Owner** Testing & Validation
**Next** With MAIN release, check selected FullDisplay normalization against matching and changed retained application bytes. Compare the eligible original when available.

## Finding

Current Full trace normalization still needs an eligible closed original with the native settings event and exact reviewed application input.

## Repair and review

The TB60 reader is installed. EV84 observed genuine settings acceptance in Full10, but QA77 invoked no normalizer on that failed collection. The retained observation confirms native settings acceptance in that collection. The identifier for an eligible closed original with the exact reviewed application input is **Unknown**.

The installed session/normalize.lua 3ED68B05 requires launcher application pins in Full mode with FullDisplay selected. session/viewer_review.lua AA796DFE checks the independent Plan and Application envelope and invokes plan/full.lua 094077A5 to read both original files. The bridge 9177B39E tests the ordinary companion and rejects a substituted selected request at the startup check, before the positive two-file read. A matching source pin does not establish branch coverage.

## Verification

Use the credited FullDisplay run in the existing Full schedule when it produces a complete, closed original with the native settings event, the original application input, and the matching authority and recipient streams. Independently verify the original run and session identities and the application input before invoking the registered path under the applicable release.

Run `live-normalize` and then `live-compare` on the same original bytes, run and session. Require the comparison to pass with 25 authority rows and 44 recipient rows. The eligible original and both passing results are pending. Independent closure is pending.

The retained-pair control is shared by WS-097 and WS-102. Current positive coverage of that branch is Unknown. See [Verification](verification.md) for the exact evidence boundary.

## History

2027-01-01 — QA Evidence matched the installed reader and ordinary fixture results. The selected application file read and live comparison still need distinct proof.

- Prior register entry, date **Unknown**. The TB60 reader is installed. EV84 observed genuine settings acceptance in Full10, but QA77 invoked no normalizer on that failed collection. Verify the registered path when complete original evidence is eligible. Handoff: After `live-normalize`, `live-compare` must pass on the same bytes, run and session (25 authority and 44 recipient rows).
- 2027-01-01. Reviewed the Full evidence grouping. The credited FullDisplay original can provide the settings and application evidence when its native event, input and streams match. WS-097 remains open.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
