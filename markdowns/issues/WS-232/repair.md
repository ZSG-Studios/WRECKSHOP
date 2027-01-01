# Repair

[Overview](README.md)

On 2026-12-31, Networking routed crash fixtures through the collection ordering check and made the import scan follow fixed relative imports in the launcher and provider. Client replaced generic error acceptance with checks for the expected refusal. The package-input regression was extended to Windows, and the paired-trial fixture checks changed source inputs through their actual reader.

## Applied source and pipeline updates

| Repo-relative path | Recorded SHA-256 prefix | Change |
| --- | --- | --- |
| `tools/pipeline/domains/gameplay/session/variants.lua` | `3E70ECB9` | Route the cutoff fixtures through the collection ordering check and require its specific refusal. |
| `tools/tests/suites/layout/cases/live-route-inputs.lua` | `BFEE17DB` → `EB46E64E` | Follow fixed relative imports. The later revision adds the launcher input loaders to the scan. |
| `tools/pipeline/domains/launch/role_checks.lua` | `BCEF70E1` (issue-specific Client save) | Check the intended failure text in each affected role refusal. |
| `game/runtime/addon-host/tests.rs` | `5FCB02C2` | Exercise the package-input link refusal on Windows. The production reader in `game/runtime/addon-host/sources.rs` was unchanged for this arm. |
| `tools/pipeline/domains/verification/contract_batch.lua` | `99FFDD77` (Engine-reviewed) | Require the expected phase and exact changed fixture in the refusal. |
| `tools/pipeline/domains/verification/contract_fixtures.lua` | `0AB3D0AD` (Engine-reviewed) | Modify and restore each isolated fixture before accepting the restored set. |
| `tools/pipeline/core/verification_sources.lua` | `738B2715` (Engine-reviewed) | Include the paired-trial fixture sources in the case input inventory. |
| `tools/tests/suites/verification-contract/cases/paired-trial-fixture-input-change.json` | `B06E9BC5` (Engine-reviewed) | Register the changed-fixture case. |

The closure covers the tested controls documented in [Verification](verification.md). The table distinguishes the issue-specific saves from the Engine review inputs. Unknown: earlier preimages except where shown, and a single consolidated final source revision for all of these arms.
