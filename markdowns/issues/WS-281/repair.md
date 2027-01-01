# Repair

[Overview](README.md)

2027-01-01 · The [three-arm pin-publication fixture](../../../tools/tests/suites/launch-entry/cases/pin-publication-requires-exact-pending-bytes.lua) retained exit 2 and the exact AlreadyExists refusal from the existing-output child. The [supervisor observer](../../../tools/pipeline/domains/launch/native/src/main.rs#L150) writes the child exit receipt before entering the post-exit job census. The failure receipt locates the failure at that boundary. Its empty-job accounting describes cleanup after observation failed. The failing Windows API and its relationship to the repaired path remain Unknown.

2027-01-01 · Startup and Selection integrated the confirmed lookup-handling gap under P26. The [Windows census](../../../tools/pipeline/backends/windows/launch.rs#L144) now routes image lookup results from both paths through one handler. The original PID still uses the acquired process handle. Other PIDs still use the existing lookup. For errors 5 and 87, recovery requires fresh accounting from the same job, zero active members and a lifetime total at least as large as the preceding total. If that fresh read proves emptiness after a partial image enumeration, the census reports the fresh total and discards the earlier partial list. Active, regressed and unavailable accounting preserve the original error. The publisher and its refusal, exit, stop and drain checks keep their existing behavior.

| Installed source | Before SHA-256 | After SHA-256 |
| --- | --- | --- |
| [Windows launch backend](../../../tools/pipeline/backends/windows/launch.rs) | `457314018B2622D800DC618041FD17C74BC172EF38ED66AD2F05F2F85F439EAD` | `03437DB1499ADC4BFF186A0753CCE39BCA6A26CD02446EE86E2DC7DC3FCA0C5F` |
| [Census acceptance control](../../../tools/pipeline/domains/launch/native/src/cases/windows_census_accepts_confirmed_exit_after_image_denial.rs) | `CB0CFCA61F5FE98242722DB6E8C700094AD3F807ABB4329C746328B108B7A9C6` | `4ED84DA9E405870E373F1FD566927FC17E645B91459C93E6110A8BD304C84CDB` |
| [Census refusal control](../../../tools/pipeline/domains/launch/native/src/cases/windows_census_refuses_unproved_exit_after_image_denial.rs) | `059556AF0F8EA012E2DE793C8291F3FECC08E1D170723D4D3D9011E4CD762432` | `6234BD1283287531367F84AD1640954C790ED130E3ECAAEDC37F4EC07D93E05D` |

The acceptance control covers either member’s image lookup failing, including a partially collected image list, followed by fresh empty accounting. The refusal control passes active, regressed and failed accounting through the shared enumeration handler and checks that the original error survives. The existing unfamiliar-error check verifies that this error still refuses without rereading accounting. J04 reviewed these exact bytes and released source readiness on 2027-01-01. [Review](review.md)

The focused proof requires these selectors on a fresh MAIN Windows release.

- `launch-entry/windows-census-accepts-confirmed-exit-after-image-denial`
- `launch-entry/windows-census-refuses-unproved-exit-after-image-denial`
- `launch-entry/observation-failure-job-accounting-on-drain-failure`
- `launch-entry/observation-failure-first-error-precedence`
- `launch-entry/observation-failure-unavailable-job-accounting`
- `launch-entry/pin-publication-requires-exact-pending-bytes`

The publication selector must establish the changed-pending refusal, exact-pending success and existing-output refusal, including normal terminal records, drained streams, complete accounting, empty-job cleanup and the original file checks. All 36 selections in the original B22 plan pinned the previous backend. Preserve those original results and requalify affected coverage against the updated source.
