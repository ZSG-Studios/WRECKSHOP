# Repair

[Overview](README.md)

The reviewed wait-and-reap correction addresses the snapshot path while retaining failure propagation. The initial failure ended the snapshot and left verify, stage, identity, capture and live operations unstarted. The exact subprocess boundary in that original failure is Unknown.

## Applied source

[process.lua](../../../tools/pipeline/domains/launch/process.lua) is the changed Launch path. The independently reviewed diagnostic postimage `BEFF0818` used the coroutine wrapper around native waiting and reaping, preserving returned results and failures and checking the zero-timeout path. That reviewed source superseded an earlier draft description. The ordinary snapshot/verify source review bound the installed file SHA-256 `18DC4608E9EE2E2A9D87C514E04906AE4CDA8FC317FC6BAC24585C2DC508083C` and source inventory `EE35FC36`. The precise preimage digest for the first process fix is Unknown. No change to shared orchestration was required by the recorded diagnosis.
