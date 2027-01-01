# WS-066 — Bind selected acceptance to the approved source

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Tooling & Builds
**Next** When MAIN releases the paired trial originals, verify that each retained selection and acceptance belongs to the same original Host.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The selected launcher handoff did not bind its acceptance comparison to the original approved source record.

## Repair and review

TB50 binds the acceptance comparison to the original approved source. The launcher fixture review checks the retained row, its locator, and the retained result as one comparison. Keep the refusal checks when requalifying either side of the comparison.

## Verification

START8 selection 3 passed [selected-original-acceptance](../../../tools/tests/suites/launch-fixtures/cases/selected-original-acceptance.lua). The register identifies current focused evidence as 385C7D69. The inspected case source has SHA-256 05DFA0BEB2A0F68C6C8D1FC81F49979C2E9006D0E003C5AA59276E8739DAB318. The fixture refuses a changed row, locator, or result. Independent live same-Host acceptance remains Unknown.

After MAIN releases the two separately reviewed GameplayZero and GameplayImpaired originals, match each approved retained source and selection to the same original Host's acceptance and closed result. Retain each leg's input review and original terminal. Review changed source, locator, or result bytes against the affected proof before carrying any prior result forward.

## History

- 2027-01-01 — Reviewed the current source and retained evidence. Live verification remains pending.
- Earlier register intake (date Unknown):
  > TB50 corrects the binding inside the reviewed owner path. Independently verify the genuine original input and refusal on changed data before any activation. START8 selection 3 passed `selected-original-acceptance`, binding the comparator to the launcher and refusing changed row, locator and result on its fixture. The genuine retained source and original Host acceptance join remain due. Testing today: `selected-original-acceptance` current (385C7D69); the same-Host join remains.
