# WS-303 — Failed worker disposal requires successful shutdown evidence

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Daybreak Recovery
**Closed UTC** 2027-01-01
**Archive UTC** 2027-01-01

## Finding

The failed-run worker drain path checks for a clean worker shutdown before selecting the native disposal predicate. A cancelled worker can therefore have a genuinely empty owned job while the provider still reports worker closure unconfirmed. The original EarlyMovement failure remains a failure; native disposal cannot establish a clean worker lifetime or successful collection.

The released joined adapter check subsequently failed with `attempt to call a nil value (global 'assert')` against fixture `E675CD07`. That failed execution remains preserved separately from the corrected passing successor and grants no provider-drain or live acceptance.

Startup corrected all three deserialized factories in fixture `7574473C` by explicitly binding their exercised built-ins. The worker-drain factory supplies `assert` and `pairs`; the original upstream refusal assertions and real status teardown seam remain present. Fresh focused retry `2F45FBAD-CD02-4BB3-80A0-8A14F26BD0F5` passed the corrected registered adapter. This establishes the focused control result, without native or live acceptance.

## Repair and review

A pure release predicate separates explicitly unverified collection disposal from verified semantic closure, preserving lossless identities and refusing contradictory native accounting. Startup integrated the shared launcher callsite and corrected the extracted fixture scopes. Recovery's repair supplement and Creator SDK's changed-input review are complete. QA Release corrected and verified source accounting for the five actual decoder consumers and the adapter's launcher/helper imports, preserving the pure disposal-host-only distinction. See [Repair](repair.md) and [Review](review.md).

## Verification

Signed verification revision `7F5E79D7` records eight passing worker cases in `EF8E4D1C`, seven source-binding selections with eight named drift refusals and restored bytes, and the corrected adapter pass in `2F45FBAD`. The latter requested, observed and completed exactly one adapter with a passing nested result and a zero-exit drained carrier. These results retain historical executed collector `16048152`; current `EDAFF374` adds a source for a separate provider selector. The failed adapter original `C2142E1D` remains retained. See [Verification](verification.md).

The original 19EEE199-A7C6-4373-8190-08A441F3E714 retains the failed release and incomplete worker closure. The signed ordinary Windows original FCE0AAAF-F281-4624-819C-80D23A217820 joins one worker start and zero exit to the same original Host, clean shutdown and complete collection with zero drops. All three original role jobs drained with closed streams and empty jobs. Provider release completed and operator custody returned. The original-only reader ED796EB0 and signed verification AB3D04CF preserve these joins. The signed focused failed-disposal and refusal controls retain their separate scope. Any broader collection review and deliberate worker-loss proof retain their own requirements.

## History

- 2027-01-01 · Warden verified signed ordinary evidence on 577EC12B and closed the assigned worker lifecycle and disposal scope under MAIN release L94.

- 2027-01-01 · Warden assigned this distinct failed-disposal cause to Daybreak Recovery. WS-170 retains the primary B timing failure and successful live closure requirement. The original records remain unchanged.
- 2027-01-01 · The fresh repair pair and independent joined source review completed. MAIN assigned the new collector proof dependency to this issue; its correction, complete source binding and focused execution remain open. Prior signed records and original failures are retained.
- 2027-01-01 · Independent dependency tracing extended the same proof gap to adjacent codec consumers. MAIN admitted the release-report and role-hold-record accounting repair and requested exact affirmative/refusal receipts, with neighboring Protocol controls included only for matching affected inputs.
- 2027-01-01 · MAIN also admitted release-stages and contact-image-wait to the same decoder accounting correction. Final collector review must cover all five traced decoder consumers, preserving the no-codec disposal control and requiring matching affirmative and original refusal evidence.
- 2027-01-01 · Repair3 completed with exact source pins. The subsequent adapter execution failed with nil global `assert`; MAIN assigned Startup the extracted-scope correction and QA Release a fresh parser/adapter retry, preserving independent jobs and matching evidence.
- 2027-01-01 · Startup handed back corrected fixture `7574473C` with independent static review. Recovery rechecked the upstream refusal and explicit extracted-scope bindings; Creator SDK owns the next joined review and QA Release the fresh executed result.
- 2027-01-01 · The corrected adapter passed its released parser and exact focused retry. Recovery matched the original carrier, selection, nested verdict and five recorded source rows; formal review/verification records and mandatory native evidence remain separate.
- 2027-01-01 · MAIN authorized this overview-only handback after signed verification `7F5E79D7`. Repair and focused review/verification are complete; state changed to Pending live verification. Signed detail pages and original failures remain unchanged, with no broad closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
