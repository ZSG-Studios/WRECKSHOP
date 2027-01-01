# Repair

[Overview](README.md)

## Original finding

NET42 lacked the required first startup physics samples. NET49 recovered the fixed startup prefix but failed later and left partial streams, preventing the complete same-session startup evidence join.

## Recorded correction

PH24 applied the source correction after QA30 review and the ES27 input freeze; ES28 passed eight existing cases without first-fence execution credit. PH28 independently evaluated PH21 original window rules against the complete NET54 terminal, bound to EN45/PK32. A first PH28 readback incorrectly required the origin entry sample; it was corrected to the observed origin return without moving the window or altering evidence.

## Dated repair record

2026-12-28: NET42 missing evidence and NET49 partial data retained. 2026-12-29: NET54 supplied the complete tuple; PH28 independently verified the unchanged startup window. The repair exceeded the turnaround target; the closure does not widen physics or whole-Full acceptance.

## Public change references

Physics PH24 applied the QA30-approved PH23 postimage to game/server/simulation/solve_probe.rs on historical base 514206316272f87f36adf7be711e82b1d9e206b3. Checked preimage: 8C7B47B88CC5F4DB6CAD5B30AA70DCE31AC12AD3C5C6670DEF338FEF18D3B7F4. Installed postimage: ECD47D046EC4916E89B2A45BC7281D17AA38C550F1EA20A8D29318796651E789. The adoption changed only that probe source, with no timing, call-site or test changes. Exact textual diff: Unknown in the read adoption record; these checked identities are retained rather than reconstructing a patch.

The purpose was to retain the required original startup solve fences without changing PH21's window. The adoption record requires both first-tick brackets, zero-visit fences, stable handles and one advance per dimension per visit; PH28's later complete original supplied the scoped proof. PH24 syntax/format and whitespace checks were source checks only, not server execution. Current source equivalence is not asserted.
