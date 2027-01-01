# WS-296 — Share identical ContactDenial role-test assertions

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Review

**Owner** Daybreak Evidence Integration, with J19 independent review

**Next** J19 reviews the exact test-only extraction, then MAIN releases the six retained decoder selectors in both Windows client-inline and server suites on matching inputs.

## Finding

Six ContactDenial decoder tests duplicated identical assertion bodies across separate client and server physical test leaves. This is a test-maintenance duplication, not a demonstrated product failure. The distinct physical leaves and filters are intentional registration boundaries and must remain.

## Repair and review

On 2027-01-01, Daybreak Evidence Integration extracted the six assertion bodies into the existing test-only parent in game/runtime/launch/contact_denial_startup.rs. Twelve physical test leaves retain their original test names and call the shared assertions. All include paths and feature gates remain unchanged. The client-only typed-presenter test is unchanged. The source before the test module is byte-identical. Parent identity changed from EF3F8964085DD8133751EB4CCD92D102FB8EBEB3F94B0FCF9F8AA1B16774018D to BB331E1BB76F7E3AF3C6E460420973DFC53D10666E1B0B378663FEEF2C30A6F1. J19 independent review is assigned but has not been recorded as completed.

## Verification

Static readback confirmed exact assertion-body preservation, paired original client/server body equality, retained twelve physical selectors and unchanged release prefix. This is not compilation or passing test execution. The six decoder selectors in native-rust-client-inline and native-rust-server require matching Windows proof under MAIN's reviewed release. Prior G2C evidence on the earlier parent remains historical; it does not execute the new helper calls.

## History

- 2027-01-01 · C27 source cleanup assigned against the eb71d739 reference. Shared tests integrated in the existing checkout; no production code, registration, tracker, jobs or Git writes in that source pass.
- 2027-01-01 · Canonical issue created after the source handback. J19 review and fresh matching offline proof remain pending. No independent closure or product regression is asserted.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
