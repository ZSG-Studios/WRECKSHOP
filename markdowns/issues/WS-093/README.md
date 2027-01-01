# WS-093 — Join impaired terminal callbacks by original ordinal

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Networking
**Next** When MAIN releases the paired trial legs, verify genuine out-of-ordinal callbacks and each callback’s original Collect and release.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The readback and checkpoint comparator join terminal events by array index, but the impaired producer can emit ordinals in a different callback order.

## Repair and review

The installed projection and paired comparator join by the original release ordinal and preserve callback order, terminal ticks, source references, and each terminal's own Collect. The reviewed source SHA-256 values are 7E63BB687FE28203F3F90A60083E6E92596D2EBDA093AB955BB63A2B92C29FD1 for [projection.lua](../../../tools/pipeline/domains/gameplay/trial/projection.lua) and 77D8F0DE9945D6697A9A1CF36B33213013BEE9CD3F77B218A1F931B0C0CD8831 for [pair.lua](../../../tools/pipeline/domains/gameplay/trial/pair.lua). Networking's independent readback matched the installed files to the focused Windows proof.

## Verification

EV65 verified QA62 against both readers. Original offline evidence 58F56EEF refused at the ordinal boundary. Corrected evidence CB1C8BAE retained the emitted order 2, 4, 3, 0, 1, 5 and all four refusal controls. Closed Windows master 7C3787DD0931A1C237FED266F5FF8665B169C75C84DA74D2BDDBC7027C38A36D, selection 9, matches the two reader pins. The five passing controls cover physical order, absent terminal, duplicate terminal, missing own Collect, and wrong release. A prior wider receipt binds different projection bytes.

After MAIN releases the distinct trial legs, verify genuine GameplayImpaired callbacks emitted out of ordinal order and join each to its own retained Collect and selected release. Independently compare the closed impaired original with the separately qualified GameplayZero original. An actual qualifying reordered callback result is Unknown.

## History

- 2027-01-01 — Reviewed the current source and retained evidence. Live verification remains pending.
- Earlier register intake (date Unknown):
  > EV65 independently verified the registered QA62 case against the old and corrected readers, including four refusals and unchanged original controls. MAIN adoption and genuine callback evidence remain pending.
