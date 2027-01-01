# WS-143 — H11 needs aligned one-second role evidence

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Engine
**Next** After setup review, applicable hold-inside proof and the H11 release, verify aligned Host and A hold, recovery and closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

H11 lacks original aligned one-second role evidence. The earlier audit also found the rendering review route uncalled and the recovery check missing a comparison to the first stock offer.

## Repair and review

Engine integrated the rendering review route, first-offer comparison, registered dispatch and supervised startup and recovery-tail handling. Addons & Experiences independently reviewed the earlier route and comparison. The Physics reader source in scope is [physics.rs](../../../tools/pipeline/domains/rendering/native/src/physics.rs) at `57C635D54F5FAAE3CBF76C2361005BD5B5697F223CA0EA96436AEA07DBA7A34C`. Daybreak owns the approved setup and selection. Use a current independently reviewed setup tied to the actual run inputs. Prior setup evidence carries only for matching bytes.

## Verification

Testing qualified `pin-routes` and `live-dispatch-targets` on their reviewed inputs after the earlier stale dispatch pin failure. BATCH-H1b passed `rendering-physics/hold-inside`. Later retained ordinary evidence includes the hold-inside control in the 68-case Last3 original (`D94C3E55`), and the H11 recovery-tail and startup-selection controls (`11F88CB8` and `FCCB8064`). Recheck hold-inside eligibility on the exact current reader and inputs before credited live proof.

After the existing H11 setup and input review, applicable offline controls and Stage 1 launch release, use one original H11 session. Bind the ordered Host and A observations to the same run, including A's pre-hold baseline, a genuine aligned one-second hold, recovery through zero debt, the first stock offer after recovery, the actual tail and clean shutdown. Read those original observations through `live-rendering-review`. This remains distinct from H12 or R16 evidence. Live result and closure reviewer are Unknown.

## History

- 2026-12-31 — Route, first-offer check, typed startup and registration work landed. Preserved the earlier stale-pin refusal and passing control originals.
- 2027-01-01 — Reconciled the retained wait, selection and hold-inside controls. One qualified H11 original remains due.

Original register intake (date of original finding Unknown).

> H11 lacks original aligned one-second role evidence.

> Testing 31 Dec, final offline review: `pin-routes` and `live-dispatch-targets` current. Owed: `rendering-physics/hold-inside` (R3), one H11 live session. Earlier: Sweep 31 Dec: source done (Engine). Only the H11 live session remains; the earlier text about uncalled review routes and menu registration is stale. Earlier: PARTIAL (wave 1, accepted by Addons & Experiences source review): `live-rendering-review` command and first-offer check added; menu registration and one live H11 session remain. Proof: `rendering-physics/hold-inside`, `layout/pin-routes`, `layout/live-dispatch-targets`. Earlier: DB147B released the typed native setup, TB94 the explicit route and TI111 the tenth ordered mode and collection path in the registry. DB148 owns the matching session-side H11 selection and setup. Require combined review, exact registered proof and genuine matched Host/A evidence. Preserve historical timing receipts. Audit: nothing calls the `rendering/evidence.lua` review routes, and `rendering/native/src/physics.rs` never compares recovery with the first stock offer. BATCH-H1b: `rendering-physics/hold-inside` passed (Testing credit); the H11 live session remains. BATCH-H2: `pin-routes` passed, qualified; `live-dispatch-targets` failed on a stale pin (`launch/session.lua` failureCode line).
