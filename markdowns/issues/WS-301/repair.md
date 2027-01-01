# Repair

[Overview](README.md)

## 2027-01-01 · Lookup contract

Updated the [scheduling recovery and dispatch guide](../../../tools/pipeline/domains/scheduling/README.md) to describe the initial bare wake, later history-unique prefixes, and refusal of ambiguous or inactive matches. The original delivery source considered only live envelopes for a bare wake, allowing a delayed wake to select later work. The installed [delivery source](../../../tools/pipeline/domains/scheduling/delivery.lua) at SHA-256 `335335333B0567C3EFDDFA6E53D0E5EB790E9F586C9A8B237F6B32F72A6A85F3` searches all same-thread historical envelopes and uses them to construct later wake keys. The [fixture](../../../tools/tests/suites/workflow-scheduling/cases/dispatch-bundle.lua) at SHA-256 `1362861ACC4302EA056C07DE48E944F631CA2C177D13DCFBAD41A3F27A0A7AED` checks historic ambiguity and later wake keys with both overlapping and wholly ended earlier work. The existing keyed lookup and active claim constraints remain part of the regression.

## 2027-01-01 · Repair record and remaining proof

The first repair start refused because the page contained its heading and backlink without substantive details. It returned no baseline, so no finish command used that attempt. The page was corrected and the refusal was retained before the fresh repair start.

The integrated delivery source at `33533533` and the bundle fixture at `1362861A` match the full digests above. QA Evidence reviewed both pins together with the retained WS-297 completion fixture at `26005DB6`. The H49 release assigns Windows proof to QA Infrastructure. The repair still needs a matching `workflow-scheduling/dispatch-bundle` result that demonstrates stale bare lookup refusal, current keyed recovery, and the key requirement after an earlier envelope ends. The phase command records the repair and carries no test result.
