# Repair

[Overview](README.md)

## 2027-01-01 · Original trace and bounded repair scope

Host authority sequence 9945, original line 9946, records request 2387 at request tick 2763 as expired, elapsed 2,922,800 ns, worker PID 33332/incarnation 1, returned identifiers null and failure null. Worker completion sequence 2382, original line 2382, records the same request/tick/PID/incarnation with reply, direction 1, steps 2378, request x=-80 mm, instance 1 and module `E021F151A74279092C013135199D3E117999BE477A75E6BE4EB80B36BF0F7ED5`.

Authority sequence 9946 publishes x=-80 mm/revision 5, and sequence 9947 commits x=-80 to -80 mm with no request or direction. This is one expired semantic exchange, not an observed worker-loss event. The adjacent accepted exchange and original checkpoints establish the movement shortfall while preserving the no-late-commit guard.

The caller walk distinguishes two elapsed values. `game/server/live/mod.rs` creates an absolute `Instant::now()+2 ms` deadline after Collect and before Prepare, then passes the same deadline with the current-tick request. `game/server/live/worker.rs` records exchange entry, takes the minimum of that deadline and entry plus 2 ms, polls, and checks the unchanged deadline before accepting completion. Its entry-to-outcome elapsed value flows back to authority `exchangeElapsedNs`. Thus the reported 2,922,800 ns is not submission-to-observation or guest execution time, nor proof that 2 ms remained at submission.

The supervisor separately records submission and uses `submitted.elapsed()` in `Request::expired`. Its 500 ms transport silence limit is distinct from the 2 ms semantic budget. A physical request may remain in flight after semantic expiry; returned identifiers are published only for final reply outcomes, so null identifiers do not prove no physical reply. The original does not split pre-entry preparation, submission, queue/write/read/publication and Host-poll timing.

Source pointers are `game/runtime/supervisor.rs`: `REPLY_BUDGET`, `try_exchange`, `Request::expired`, completion-poll and transport deadline checks; `game/server/live/worker.rs`: `exchange_inner`; `game/server/live/mod.rs`: deadline construction, exchange call and outcome forwarding; and `game/server/live/observations.rs`: `exchangeElapsedNs` serialization. These source joins explain the observation contract, not the particular runtime delay.

No source patch is justified as a proven correction yet. The minimum missing split is remaining budget at exchange entry and submission versus completion-ready and Host-observation time, correlated to the same request/incarnation under explicit native clock provenance. If that cannot distinguish the cause, a separately justified bounded diagnostic can join supervisor dequeue/write/read/publication; endpoint timing is added only for a remaining material gap. MAIN's existing diagnostic admission and exact source reservations govern that work. Do not widen or move the deadline to recover preparation time, replay expired movement, change authored positions or bypass refusal controls.

The Incompatible held-image handoff-to-registration bracket of 39.734 seconds is a separate observation, not image-open timing or proof of this request's cause. WS-307 owns the Protocol barrier, WS-311 the generated attempt metadata and WS-303's scoped failed-disposal correction remains separate. No product, frozen helper or original was changed during this intake.

### 2027-01-01 · Reviewed native diagnostic integration

Integrated the reviewed, explicitly selected Protocol diagnostic without changing the worker wire, authored movement, absolute 2 ms exchange cutoff, separate 500 ms silence limit or refusal to commit an expired result. The original request-2387 delay and missing movement remain unexplained. This is instrumentation and control preparation, not a verified runtime repair.

The supervisor now retains bounded request-correlated timing observations, preserves the original cutoff and elapsed samples, defers Host metadata publication until the final outcome and elapsed sample, and retains old-request attribution on late drain. The ordinary unselected paths take no diagnostic timing samples or deferred scans by source inspection. The shared intent policy requires positive signed-range identities/ticks, an inclusive 3–16 tick window and 1–512 points. The common worker command removes the Host-only selection on initial and replacement launches; effective child inheritance remains untested.

Selected installation binds the actual recorder tuple and trace, derives fresh owned output siblings, and keeps timing and native issuance-stage schemas separate. Native staging is enabled before issuance, retained outside the App, and snapshotted after issuer shutdown using a bounded nonblocking handoff. Detached writers explicitly report incomplete output. Missing rows, drops, partial output and failed creation do not prove absence, delivery or closure. The actual launcher/decoder pairing, custody and anchored-window admission remain separate prerequisites; no diagnostic was launched.

Integrated source identities at this handback:

- `game/runtime/supervisor.rs`: `A3EBE63AA62AAD9C01D76CC338CC7C3E03AB704C6D64B3C2FD4148273FAC4C6C`.
- `game/server/live/worker.rs`: `BF8CC5A04C878BE6D2A491964F15F772A83C767E42FA2D4014117483403C2180`.
- `game/server/live/observations.rs`: `8406F3A677B6AE74024884AFEB1075D2BD3808287E90491F8B3512D5DE4D0380`.
- `game/server/live/mod.rs`: `F3CD35FC20191B7952874C3518E266E2A3089ED08555FF4E45AACCD08B327675`.
- `game/server/mod.rs`: `CCC785AF2717204EDA5E914BD1BD7BC5E1EEFFA241D69D3E741B7E2CBA04BD40`.

Seven non-overlapping timing leaves, four approved persistence leaves and four actual queue-control leaves plus their shared helper are staged. The separate Startup control tree and authority adapter retain their respective ownership and review. One persistence refusal leaf awaits exact review of its pre-write path assertion; installer and effective-worker controls remain pending. Registry, include/source closure, platform/path preflight and separately released compiler and focused execution are still required. No Rust parse, compile, test, native build, live run, functional acceptance or issue closure is credited here. Preserve the independent no-late-authority-effect control and all original failed evidence.
#### Subsequent control staging on 2027-01-01

The corrected fifth persistence refusal case is now integrated with its path assertion before the occupied-file write, alongside the other four persistence and four queue controls. The seven timing controls remain non-overlapping with the eleven Startup controls; registry owners must preserve the original 196 cases. No case executed.

The approved direct-include conversion preserves the Startup test namespace and function bodies. Current supervisor source is `534AA3E0D295318596CB8D1EB287B439CFC94536154141499012C2E164F3D8AF`; observations source is `E031F1C2ECD63D70916261DAD3C55F666ED6487F364BCB2F770DC6E77714FD23`. Other source hashes above remain unchanged. Complete physical canonical-path staging, obsolete-path retirement and merged registry/source closure must be established before compiler or test admission. Installer and effective-child-environment controls remain separate pending work. The issue remains Repairing; neither the original delay nor any runtime correction is proved by source staging.