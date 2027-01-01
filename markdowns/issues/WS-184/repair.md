# Repair

[Overview](README.md)

2027-01-01. Client distinguishes parked, connecting and connected state. A live connecting endpoint must request and complete the pending disconnect with no baseline epoch. The launcher’s installed plan reaches this path, and its status reader accepts the matched no-epoch request and completion.

## Source changes

The installed [Client leave system](../../../game/client/play/leave.rs) is `83D5452842CF5BFD45B695FBA378684DDAE26D041D1890DDD148A67902BBCFC4`. Its endpoint query admits Connecting as well as Connected, and it records the pending request separately from no endpoint and an epoch-bound Connected quit. Installed [launcher status handling](../../../tools/pipeline/domains/launch/status.lua) is `1C163BFC305B5C557E97A9DF16579E9696CEEC94120F2BC4086D1247FB041AC0`. It requires the matching pending disconnect with no epoch. [Role ordering](../../../tools/pipeline/domains/launch/role_order.lua) supplies the single-client PendingConnection route. The exact earlier before-images and historical route revision are Unknown. The current Connecting and Connected cases remain separately pinned in the overview’s original evidence.
