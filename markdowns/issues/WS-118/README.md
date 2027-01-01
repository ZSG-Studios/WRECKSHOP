# WS-118 — Keep presenter process and capture identities distinct

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Addons & Experiences
**Next** After the credited ContactDenial run closes, independently match native PIDs and full-width capture identities to the original Host, A and B attempts. Retain 2C1D443A at its historic wide-ID control scope.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The presenter normalizer compares the native Windows process ID and the separately assigned capture ID as if they were the same value.

## Repair and review

The integrated presenter reader binds the native Windows PID to the original child and retains the separate full-width capture identity for downstream comparisons. The current presenter source is 9AC293DA. The reviewed fixture FF70D9A6 preserves native PID mismatch cases and adds missing, duplicate and late original presenter cases.

## Verification

2027-01-01. Original Windows offline launch-fixtures run 9374DC8A passed 16/16. Its single contact-join case executed one positive and nine refusals on fixture FF70D9A6. Master EA7D4582, selection 7561529E, case receipt 56DFA84F and detailed result D88AF44F match the original run. This is synthetic fixture evidence.

After the credited ContactDenial run closes, independently match native PIDs and full-width capture identities to the original Host, A and B attempts. Retain 2C1D443A at its historic wide-ID control scope. The credited live result is Unknown.

## History

- 2026-12-31 and earlier, retained register history. The original entry records the following evidence and earlier disposition.

> QA64 verified the corrected AD28 with distinct typed IDs, both full-width original capture references and twelve focused checks. Combined integration and original-child evidence remain pending. D104-CONTACT `ED49C9C1` failed `scenario-distinct-pids-and-wide-captures` on its original cue expectation. D104-CONTACTR `2C1D443A` passed the corrected A line 511 and B line 9 and wide distinct PID/capture controls on current pinned inputs. Original live child and capture evidence remains due.

- 2027-01-01. Reconciled the applicable original proof and current integrated source. The issue remains open at the state above.

- 2027-01-01. Independently matched the installed fixture to the completed case and its one-positive, nine-refusal result.
