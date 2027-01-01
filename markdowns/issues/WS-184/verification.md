# Verification

[Overview](README.md)

2027-01-01. All four matching Windows offline controls passed. Existing row 1 still requires A:1 alone, no Host/B/worker, no baseline, original UserRequested, signed zero exit, and verified cleanup. Release-to-observed-exit must be below 10 seconds and provisioning-to-stop-return below 60 seconds. A timeout or forced stop cannot satisfy the requested clean path.

## Evidence reconciliation

2027-01-01 12:59:13 UTC. Launch-terminal master `1C3A6D3CCA149596A7EEF6BC9629288E88E84F50DE67BE6C06668396FC7ED26C` passed. Its pending-quit and startup-stop leaves match current launcher status `1C163BFC305B5C557E97A9DF16579E9696CEEC94120F2BC4086D1247FB041AC0` and role ordering `38FA0F0A05DAB88DF87E0C4F88965C11CD4FE50F62E2F5116E12F027570C6BCA`. The two Client receipts in the overview match Connecting source `48D1106CEE1648E9913C8FCEEBA3B510096908A6B402E15B9B96A9C99E907E89` and Connected source `75E5BAFEEE28A3FDB9443A314AF390D8B1D33ECB1A8D885B1D9FC4E68EA996A1`. These matching offline controls need no repeat on unchanged relevant inputs.

The exact next trigger is binding the current ordinary Client, matching launch helper and fresh stage, followed by MAIN's separate announcement and release of existing row 1. Require a real A:1 connecting endpoint before any baseline, no epoch, original UserRequested, signed zero native exit and verified drained empty owned job and cleanup. Release-to-observed-exit must be strictly below 10 seconds and provisioning-to-stop-return strictly below 60 seconds. Use the original observed exit edge on the same timing basis. No Host, B, worker or forced stop meets this one-client case. Live credit remains Unknown.

## 2027-01-01 · Windows live PendingConnection row 1

The credited Windows x64 PendingConnection launch `334BFA47-E354-4D53-82A2-804CA125AAE5` passed. The closed result SHA-256 `74A66B6E1F3251096986A6033095C45A524F070E1C4F77448307DFFFAF3EA80F` binds the launcher SHA-256 `A57FFDE9D2CBB115A1FF6DCDE6F5CDB0B446998855B89CC1629203BB69E78756`. The outer terminal `2D4D8DEDE7DA4F95DFF74A50341B94F6C40B7356D7F02E767A0AE1205F1CC203` exited zero with both streams drained and one observed Client A window. Source snapshot `6D2F33DE67617EE0409AC5E44683302521EC9C60067DEA4C1E512AB5E80BB52C` matched all 104 recorded inputs before and after the run. The stage, adjacent pins and ordinary Client image matched the released inputs.

The sole live role was original graphical A attempt 1. Its ready, release and connecting observations matched the original attempt and installed endpoint before any baseline, with Connecting observed 313 ms after release. The closed trace retained all 204 frames with no epoch, confirmed tick or dropped rows. The ordered Client output recorded the no-epoch PendingConnection leave request, followed by the matching UserRequested disconnect. No live Host, B or worker started. The native exit proof `E0FDA7FEB51BADF5735CA27C8800B428B0223C29E0716A0A7D85DF2D58600112` and terminal `8B3F0150269E13B684765F861DF821602A902428EBFDCD630480FC69FC146AFC` bind signed exit zero, closed drained streams and an empty owned job. The provider released the connection and verified credential removal. No timeout, forced stop or cancellation occurred.

On the same launcher clock, release to observed exit was 5,625 ms, below 10,000 ms. Provisioning to stop return was 29,438 ms, below 60,000 ms. QA Evidence independently matched the original observations and signed results. This verifies the requested pre-baseline quit. The existing offline controls retain their recorded scope. Warden owns closure review.
