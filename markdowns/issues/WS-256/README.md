# WS-256 — Host control publication exceeds cutoffs

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Integrated pending offline verification

**Owner** Daybreak, with Networking review

**Next** Review B23 hold-window evidence against changed holder and orchestration inputs, obtain only missing current proof under MAIN release, then verify eight on-time controls in credited Full run 5.

## Finding

Host controls in Full runs 5 and 6 could not meet their cutoffs. The original object.control route released the input hold and performed three fully re-verified helper calls: about 5.6 seconds in sample EC36A786 versus cutoffs of 0.67 to 1.1 seconds. That Lua route had never run a control.

## Repair and review

The recorded design uses one planned existing-holder hold across the control block and preserves the cutoffs. The current intake records the control hold meeting its measured limit in all five EARLY-MEASURE samples. That is bounded timing evidence, not proof of all eight live controls. Exact final implementation digest, final combined reviewer and matching full offline-case terminal: Unknown.

## Verification

Next decisive check: reuse matching original offline hold and publication cases, or run only missing affected cases on a separate release; then credited Full run 5 must apply all eight controls before their cutoffs with exact read/receipt/application sequence. Run 6 separately serves its selected Full-family obligation. WS-144 depends on this result. Preserve EC36A786 and all five EARLY-MEASURE samples; do not widen cutoffs or treat a timing sample as live acceptance. Credited run-5 closure and independent closure: Unknown.

Existing proof grouping: the original-to-proof reconciliation dated 2027-01-01 keeps this issue's distinct offline and live witnesses; no unrelated result supplies closure. Changed bytes invalidate only affected review and proof, not unchanged original evidence.

## History

- 2027-01-01: Migrated the preserved public register intake into this dedicated page. No new execution or closure. Earlier intake dates and evidence identities remain below. Where not stated, the original finding date is Unknown.

### Preserved prior intake

| ID | Original finding | Owner | Prior progress and requirements |
| --- | --- | --- | --- |
| WS-256 | The Host controls in Full runs 5 and 6 cannot meet their cutoffs: `object.control` in `daybreak/connection.lua` releases the input hold and runs three fully re-verified helper calls, about 5.6 s in one sample (EC36A786), against cutoffs of 0.67 to 1.1 s. The Lua route has never run a control. | Daybreak, with Networking review | Control hold met its measured limit in all five EARLY-MEASURE samples. Closes on its offline cases and run 5. Earlier: Design (Queue.md, "Host controls in Full runs 5 and 6"): one planned hold over the control block with the existing holder; the cutoffs stay. Drafting. Closes when its offline cases pass and credited run 5 applies all eight controls before their cutoffs. WS-144 depends on it. |

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

### G2C functional reconciliation

2027-01-01 G2C closed-original reconciliation: native-rust-server completed 196/196 on original C66C272E-8A46-44E1-82DC-1E6E41AD0F38. Native and outer signed exits were zero, streams drained; carrier finished 13:05:24.5712223 UTC and original owner released 13:06:36.7525044 UTC. Master result SHA-256 4BFA0B223981BF92EEBA400C0ABC46CF308702BA7FE2011D38825C2FF092C687. Original server harness SHA-256 A061E5E9C9D56AA806A8B7CFA0CF961C3A8F8CF886797BE142096C39A62D159F. This reconciliation reuses the closed original and starts no new check.

The non-diagnostic native-rust-server/control-publication-never-shows-a-partial-file leaf passed. Leaf receipt SHA-256 EA878CC9EE166D820C74BE34413033A23CF005EF5A411EAF5E6678A1604C6BA3; source game/shared/networking/cases/connection/control_publication_never_shows_a_partial_file.rs SHA-256 EB61E068263F69B82D4C890C637F70F6F46F3E428C1F240B0FB3A888D7A440B8; declaration game/shared/networking/connection.rs SHA-256 3A2EF82D1B80E3DB0711A4CC1D13512E08C61AAC4825D5CD230A78ABF2C45F1F. Both current source hashes matched the original leaf. The prior Unknown publication-test result is superseded for this exact case only. This supplies the applicable atomic-publication control, not the complete Daybreak hold-window suite or live control-issuance route. The five EARLY-MEASURE samples retain their original measured-limit scope. The 2027-01-01 readback recovered B23 run 184D04DE-7193-4A3A-8BE6-99977D046B90 passing launch-terminal/control-hold-window, with matching current unit, descriptor and control-window module. That exact historical result is no longer Unknown. Current full hold-window applicability remains Unknown because 38 of 312 recorded inputs changed, including imported holder functions and orchestration; unrelated replacement-holder controls and contact hold-repeat cannot substitute. Still outstanding: join the exact applicable hold-window outcomes, then credited Full run 5 applies all eight controls before unchanged cutoffs with original read/receipt/application evidence. WS-144 remains dependent; no cause of its historical step-29 failure is inferred.

Review scope: Daybreak independently read the closed owner release and exact passed leaf, checked its retained receipt hash and compared current public source/declaration hashes. No new security analysis, functional execution or independent issue closure was performed. Changed affected source or dependency bytes require only their applicable proof join to be refreshed; unrelated matching evidence remains retained.
