# Verification

[Overview](README.md)

2027-01-01. All four matching Windows offline controls passed. Existing row 1 still requires A:1 alone, no Host/B/worker, no baseline, original UserRequested, signed zero exit, and verified cleanup. Release-to-observed-exit must be below 10 seconds and provisioning-to-stop-return below 60 seconds. A timeout or forced stop cannot satisfy the requested clean path.

## Evidence reconciliation

2027-01-01 12:59:13 UTC. Launch-terminal master `1C3A6D3CCA149596A7EEF6BC9629288E88E84F50DE67BE6C06668396FC7ED26C` passed. Its pending-quit and startup-stop leaves match current launcher status `1C163BFC305B5C557E97A9DF16579E9696CEEC94120F2BC4086D1247FB041AC0` and role ordering `38FA0F0A05DAB88DF87E0C4F88965C11CD4FE50F62E2F5116E12F027570C6BCA`. The two Client receipts in the overview match Connecting source `48D1106CEE1648E9913C8FCEEBA3B510096908A6B402E15B9B96A9C99E907E89` and Connected source `75E5BAFEEE28A3FDB9443A314AF390D8B1D33ECB1A8D885B1D9FC4E68EA996A1`. These matching offline controls need no repeat on unchanged relevant inputs.

The exact next trigger is binding the current ordinary Client, matching launch helper and fresh stage, followed by MAIN's separate announcement and release of existing row 1. Require a real A:1 connecting endpoint before any baseline, no epoch, original UserRequested, signed zero native exit and verified drained empty owned job and cleanup. Release-to-observed-exit must be strictly below 10 seconds and provisioning-to-stop-return strictly below 60 seconds. Use the original observed exit edge on the same timing basis. No Host, B, worker or forced stop meets this one-client case. Live credit remains Unknown.
