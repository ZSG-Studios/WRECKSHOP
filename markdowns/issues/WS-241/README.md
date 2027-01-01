# WS-241 — Required suite with a missing manifest is misreported

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing & Validation

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The registry reported a required suite that lost `suite.json` as unported. Suite listing could succeed with fewer cases and discard the invalid-suite reason and detail.

## Repair and review

Testing & Validation changed the registry to report the required suite as missing and preserve the original invalid-suite error. Tooling and Engine accepted the correction. Engine reviewed the follow-up case (`506DB0C4`) and registry control (`60D3D3CB`).

## Verification

`required-manifest-lost` passed in `4D04708B` and `unknown-suite` passed in follow-up `5BDC2D48`. The registry and supporting contract fixture bytes were unchanged between those accepted checks. If required-suite classification or error propagation changes, verify both controls again.

## History

2026-12-31 — The missing-manifest result was credited first. Warden recorded closure after the invalid-suite follow-up passed.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
