# Verification

[Overview](README.md)

## 2027-01-01 · Offline verification pending

The author read back the two installed files and the call sites. No build or test was run on the changed inputs. After J20 review and a matching MAIN release, run these existing Windows offline selectors:

- [steady-host-trace-closure](../../../tools/tests/suites/rendering-performance/cases/steady-host-trace-closure.json) for paired evidence binding, closure and unavailable coverage outcomes.
- [presentmon-intervals](../../../tools/tests/suites/rendering-performance/cases/presentmon-intervals.json) for interval grading.
- [presentmon-refusals](../../../tools/tests/suites/rendering-performance/cases/presentmon-refusals.json) for evidence refusals.

Retain the exact source pins, case results and original terminal. Historical rendering suite passes predate this cleanup. These selectors verify the offline reader and do not supply live presentation measurements.

## 2027-01-01 · Windows offline verification

The ordinary offline Windows run 7CB6480F-8E1F-4C03-862A-A9C204BB5AAA passed all three selected cases on the reviewed cleanup. Master 509B0421 and outer terminal 503CD1FC establish the passing run, exit zero and drained streams at 15:47:23 UTC. Each selection preserved its requested, observed and completed case identity and all 143 captured source pins. The sources include timing.rs DC7EFAFF, presentation_pair.rs D00ABAAC and performance.rs 266B671D. The Windows x64 analyzer produced by the pinned compiler matched 35759D76 across all three run-owned copies.

- steady-host-trace-closure passed in selection F2402389, native result 30ED7ACC. The paired fixture exercises original evidence binding, the paired measurement and missing, changed or crossed evidence controls.
- presentmon-intervals passed in selection A2B2DB16, native result 961B07B8.
- presentmon-refusals passed in selection F49B7FE8, native result 7096A190.

Postflight matched the original plan, selection and native receipts, admission and done markers, and 186 before-and-after preflight pins including the compiler and installation inputs. An independent scope review matched the three original cases. This verifies the offline analyzer cleanup. Live performance remains tracked in WS-063.
