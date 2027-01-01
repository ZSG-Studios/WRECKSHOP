# Verification

[Overview](README.md)

- 2027-01-01 · Runtime proof is pending a fresh MAIN release for the existing workflow-scheduling checks.

- 2027-01-01 · Windows proof remains outstanding on dispatch-thread 646D19F4, delivery.lua 6C67EEB1 and intake.lua A3029131. The existing workflow-scheduling/dispatch-thread case covers missing baseline, writer release without completion, advisory bypass, unchanged and stale pages, placeholder and control-character appends, duplicate metadata, mismatched finish digest, wrong phase, duplicate finding, valid completion and stale review after a later write. After independent review and a fresh MAIN release, run the focused case and the existing workflow-scheduling suite to check legacy recovery and disjoint non-issue work. A distinct successfully updated finding on non-issue work still needs passing evidence. No runs occurred during integration.

## 2027-01-01 — Windows offline proof

On eb71d739 with the reviewed scheduler changes, read-only Stage 1 recovery receipt B77765DD returned revision 4 and parent 0A78F4F8001268B34528FE310DACD3DE5877F5F3D4AD7C95DADA81B09606D182. Exit was zero with drained streams and empty stderr. The four original records retained hashes 4AB66C9A, 459E006B, 8F4D0AEE and DE9267EB. No fifth revision or pending file appeared. This proves continuity of the retained operational history. The dispatch-thread fixture separately exercises the saved issue hold.

The first full run DD4AD6D0 (master 2D7677F3) failed at dispatch-helper-only, ordinal 102, with Missing reviewed handoff (leaf ADE0B72B). The first 101 leaf passes earned zero committed completions. The fixture correction from 1648E229 to D5F974F9 preserved refusal of an unsupported routed completion before exercising the independent completion case.

The ordinary focused run 6223F0F8 (master 3F41D278, terminal 24208C4A) passed dispatch-helper-only, dispatch-thread and dispatch-bundle in order, 3/3. The subsequent full workflow-scheduling run A42B1CB3 (master BB5A16F1, terminal B7953196) passed 109/109. Requested, observed and completed order matched the original receipts. All 163 full runtime input pins matched, including delivery 33533533, intake 98641372, thread 26005DB6, bundle 1362861A and helper-only D5F974F9. These results cover the original failure, current and legacy issue completion, the separate finding update, retarget refusals and retained history within the reviewed Windows scope.
