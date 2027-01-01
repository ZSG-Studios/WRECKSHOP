# WS-002 — Replacement misses the rejoin cutoff

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Daybreak, with Networking review
**Next** After MAIN releases the matching Windows rejoin inputs, verify the original crash, replacement admission and first matching baseline by Host tick +210.

## Finding

Replacement startup still misses the authored before-expiry cutoff. NET94 P45 crash10 observed Host tick 1739 against deadline 1736, with empty replacement logs and no baseline or native admission/retirement proof. NET85 observed 1741 against 1736. The exact cause of the remaining end-to-end miss is Unknown. The hold starts at +94 and the first matching replacement baseline is due by +210.

## Repair and review

The native input holder replaced the first design's engine-identity retention. Daybreak owns the launcher work and Networking reviewed the public holder and timing paths. The launcher records actual replacement request, confirmation, supervisor start and running/start observation tied to the same acquisition. The current fixture additionally checks a holder dying during an outstanding pipe wait and exactly-once cleanup. The formerly missing early refusal without a holder and sleeping pipe check were reviewed by Networking.

## Verification

Last11 run `72BE54EB-1F84-4ED1-8827-88C202D0D19C` passed on fixture `226AF03E` and native holder input `7B75B40A`; release `11274BA8` and independent Networking readback matched all 188 direct inputs. This verifies the functional holder checks, including cleanup, in that fixture. B19 `55FAF059-BFDE-46F1-871F-A5FB87BBE5C1` passed 28 replay cases, including before-expiry ordering and equality refusal. Neither measures the live replacement.

After the current matching holder controls and a fresh Windows live release, obtain independent originals for the applicable rejoin variants. Require the real same-attempt retirement and replacement admission, native last receive and expiry, first matching baseline and frame by +210, original checkpoints and clean teardown. Retain the applicable original crash-before-+150 condition. See [WS-022](../WS-022/README.md).

## History

- Earlier waves recorded a partial source repair. Networking accepted the holder design subject to eight conditions. MAIN accepted write refusals on held files and required that live release leave tracked files and the Git index untouched while retaining engine and source comparisons.
- The earlier timed block passed 0 of 5 samples, and the change was restored there. Earlier EARLY-MEASURE ticket samples were 277.5 to 1246.5 ms against 110 ms. The historical 110 ms launcher-only limit was later withdrawn.
- B2-D7 was withdrawn. Preserve NET81, NET85 and NET94. The direct timing route was assigned to MAIN and native capture remained an independent input.
- Daybreak reviewed the compact-publication refusal on launcher source `FE817F4D`; Networking accepted the companion holder support `7E232D29` and the terminal holder cases on those launcher bytes. The registered controls cover role-start binding, holder refusal, missing holder and pending quit (`3C8AB83F`), plus the four `launch-entry/role-hold-*` selectors. At the earlier review the missing-holder execution and four selector results had not been read, and the prior `immediate-after-crash` result used stale checks.
- 2027-01-01. F Last11 `39CB3B86` passed on fixture `5942C441`, then the current Last11 proof covered the added in-flight loss checks. The live deadline remains open.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
