# WS-070 — Align selected launcher envelope bounds

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Tooling & Builds
**Next** When MAIN releases both trial originals, verify each selected startup envelope and retain oversized-publication refusal.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The selected launcher candidate still uses two stale envelope length checks from before the final typed contract.

## Repair and review

TB51 aligned the two length checks to the approved 8192-byte limit. The caller validates the original row before publishing a selection. The reader checks the LF-inclusive locator. Review both call sites and source-binding refusals together.

## Verification

[Selected row envelope](../../../tools/tests/suites/launch-fixtures/cases/selected-row-envelope.lua) accepted 8192 and refused 8193, wrong offsets, and wrong delimiters. START8 selection 1 and START8R 4BFDE15C are retained. The register lists current control evidence 274B6909 and 264F551D. The later [producer boundary case](../../../tools/tests/suites/launch-fixtures/cases/selected-row-producer-boundary.lua) covers the earlier audit gap on fixture inputs. The inspected producer case has SHA-256 72A85A0F516A764EB98B7AA1E722191958626AF202FD87CB924EFC5E72320FA9.

After MAIN releases the separately prebound GameplayZero and GameplayImpaired originals, independently match the valid selected startup envelopes to their original Host and both timed admission or baseline records. Preserve oversized-publication refusal coverage on the actual qualified caller. The genuine same-Host binding is Unknown.

## History

- 2027-01-01 — Reviewed the current source and retained evidence. Live verification remains pending.
- Earlier register intake (date Unknown):
  > Sweep 31 Dec: producer case done (`selected-row-producer-boundary` 72a85a0f, passed today). Only the live proof remains. Earlier: Wave 1 added coverage: `launch-fixtures/selected-row-producer-boundary` (passes on current code; not live proof). Earlier: TB51 aligns the exact checks with the approved bound. Independently verify valid and oversized inputs and preserve the existing source-binding refusals. START8 selection 1 passed `selected-row-envelope`: 8192 accepted, 8193 refused, with wrong offsets and delimiters refused. The input comparison found only a later worker-interruption Lua change outside this fixture body. Preserve review of both production call sites and exact source-binding checks. START8R `4BFDE15C` independently passed the envelope selector on its terminal inputs. The current Daybreak caller checks the original row and length before freezing `selection`, and the launcher reader checks the LF-inclusive locator. Full caller proof of oversized publication refusal and valid same-Host binding remains due. Audit: no registered case drives the producer and shows no pending or final selection at 8193. Testing today: `selected-row-envelope` (274B6909) and `selected-row-producer-boundary` (264F551D) current; same-Host binding remains.
