# WS-184 — Quit an installed client endpoint while connecting

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Client
**Next** Once current ordinary Client, helper and stage are bound and MAIN announces and releases row 1, verify the original no-epoch PendingConnection quit and clean native exit.

## Finding

A client could classify an installed connecting endpoint as no session and skip disconnection on Quit. The earlier launcher status audit also found a positive-epoch-only acceptance path that refused a valid pre-baseline leave.

## Repair and review

The Client leave path now distinguishes no endpoint, an installed connecting endpoint, and an ordinary connected endpoint with its bound epoch. The installed plan has a reachable `PendingConnection` step. The launcher recognizes the no-epoch request and waits for the matching disconnect. The prior “not reachable” note below records the earlier plan state. Reviewed source includes [leave.rs](../../../game/client/play/leave.rs) `83D5452842CF5BFD45B695FBA378684DDAE26D041D1890DDD148A67902BBCFC4` and [status.lua](../../../tools/pipeline/domains/launch/status.lua) `1C163BFC305B5C557E97A9DF16579E9696CEEC94120F2BC4086D1247FB041AC0`. Client, Engine Suites, and launcher review preserve parked and connected outcomes as separate cases.

## Verification

Independent January 1 readback confirmed all four matching G2C offline originals.

- Windows launch-terminal 67/67, master `1C3A6D3CCA149596A7EEF6BC9629288E88E84F50DE67BE6C06668396FC7ED26C`. Pending quit leaf `AE9A1E428749F7F070DE626B6FE51BDC5BDF5175F624D72FDDBE7455D8F70D02` and startup-stop leaf `D0B13B5AB1C5CD43AB674B7639BEB770B2CB6B971E3AEEF5E5DB1F572F13128B` passed. These are newer than the historical 64/64 below.
- Windows native client-inline 77/77, master `1C0E896DDD6969115C5B65645900BA50926795D00771F88C7C290026BAA7C7B2`. Connecting leaf `55F2143B96F7181997A8EB7B66804AE9D048FC9772D1675AA0E40339A200B68F` and Connected leaf `36D70BE80BECA9DEB7F09D9D956E91E7F787FE1595C38FE96741EB34D265495C` passed. Their current case source hashes still match.

The fresh decisive proof is existing row 1. After current ordinary client, helper, and staged inputs are bound and MAIN announces and releases the one-window run, obtain original A attempt 1 with a real connecting endpoint before any baseline, no epoch, a `UserRequested` disconnect, signed zero native exit, drained empty owned job, and credential removal. This run has no Host, B, or worker. Require release-to-observed-exit below 10 seconds and provisioning-to-stop-return below 60 seconds. Forced cleanup, timeout, or a separate epoch-bound Connected result supplies no closure for this issue. Matching credited live evidence is Unknown.

## History

- 2027-01-01 UTC. Reconciled ordinary Windows and registered control originals against matching source. The named live original remains outstanding.

- 2027-01-01 UTC. Split the preserved issue into its own page and reconciled the current Windows evidence with the independent live-proof mapping. No closure or test release was recorded.

### Prior public intake

**Original finding**

Client leave could classify an installed connecting endpoint as no session and skip disconnect.

**Original progress and required proof**

The plan step exists: `daybreak/plan.lua:30` (`PendingConnection=true`) and `launch/role_order.lua:30`. Offline: `launch-terminal` 64/64 (5E30F014), run after `worker_lifetime_support.lua` 050902e7 was saved. Missing: credited live run 1 (`--mode=PendingConnection`, one client, no Host), not released. Earlier: PARTIAL (waves 1 and 2). `daybreak/launch.lua` now accepts a pending-connection quit, but no reviewed plan step carries `PendingConnection`, so it is not reachable live. Proof: `launch-terminal/startup-stop-preserves-failure`, `launch-terminal/worker-lifetime-pending-quit`. Earlier: Client integrated the leave correction and parked-close control. Engine Suites released two controls for TI registration: `native-rust-client-inline/connecting-close-disconnects-before-successful-exit` and `native-rust-client-inline/connected-close-disconnects-bound-epoch-before-successful-exit`. After reviewed registration and release, verify both with the parked control. For live pre-baseline quit, require the original pending-connection request, actual `UserRequested` disconnect and clean native exit. Require matching originals for the connected epoch-bound request. A transport timeout or forced cancellation cannot establish clean shutdown. Audit: `launch/status.lua` `stop_failure` accepts only a local leave with a positive epoch, so the required pre-baseline quit (`pending_connection`, `epoch=none`) would be refused. Testing today: `startup-stop-preserves-failure` and `pending-quit` current.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
