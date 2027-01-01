# Verification

[Overview](README.md)

## 2027-01-01

The 2027-01-01 B12 D6EBD867 passed both affected selectors on its recorded inputs. Match final registered inputs before reuse and complete the remaining post-WS-002 ordinary P3 checks.

### Exact B12 and B6 boundaries

B12 D6EBD867 master EBC03312FC3BDD1FA418F3F29CED5F7B982A0D8C883C4F143B1DBB27653C39C2 completed both `build-target/notices-starts-cargo-guarded` and `build-target/inherited-settings` on the recorded Windows inputs. Compare the current checked Rust binding, native fixture, guarded Cargo target, inherited configuration and registered selectors before carrying their proofs. Changes to the separate `source-names` reader can require a B12 update for that selector alone. The prior P3 failure 039A3916 remains preserved.

B6 CD11D99E completed all 32 `build-dotnet-pack` cases with master 373AE90D38AD9C65FCD5E886207D1136E56ABEAE72569DFEF25D2680DE2C4FFF. Its original is complete. The guarded notices and inherited-settings results come from B12, and final P3 acceptance is still due.

### Final-pin reconciliation

Rehashed the original B12 D6EBD867 case receipts 034B9ACD for build-target/notices-starts-cargo-guarded and B4452590 for build-target/inherited-settings. Both are passing leaves in the original 91/91 target selection under master EBC03312. The checked native Rust reference, fixture dispatcher, guarded Cargo caller, notices source, inherited configuration and their descriptor pins match the current checkout. Eleven shared B12 pins changed: nine in the workflow MAIN project and two native consumer inventory sources. The notices case reads the current reference pin, exercises the actual guarded Cargo caller through its fixture, and supplies its own native notices stub. The inherited-settings case uses the inherited environment fixture. Neither runs the varied native consumer inventory or reads workflow MAIN source text. Those suite-wide differences affect the separate source inventory checks, not these two leaf proofs.

Both B12 receipts remain applicable for their exact focused scope. No separate rerun of either selector is indicated. The original failure 039A3916 remains historical. The existing final ordinary P3 obligation still waits for the documented WS-002 trigger and its separate MAIN release. No new test ran during this reconciliation.
