# Verification

[Overview](README.md)

2027-01-01. The Windows client-inline clock capture failure leaf and the launcher startup-stop preservation leaf passed. QA83 still records the tick 2748 → 2756 jump and exit 1 at frame 1537. Keep the 110.1569 ms interval separate from the held-pair opportunity. Eligible original confirmation timing and settlement remain outstanding.

## 2027-01-01 P1 arrival and rendered-frame evidence review

Rehashed the G2C A/1 capture-failure leaf DE8E945C, and rechecked the installed launch collector 9B178CBE, client clock AA557832 and capture source E1792A1D. This validates the failure-side evidence route only. In QA83 the authored input miss is later than the deliberate hold and all four frame opportunities. The 110.1569 ms interval and subsequent 2748-to-2756 advance identify the observed apply window. Render completion and PF1 application do not establish when the confirmation first became available to the client.

On the eligible credited ordinary EarlyMovement original, keep the same A attempt and epoch. Join the original clock trace and available runner/late-frame marks to actual confirmation availability where that stage is observed, the applied advance, authored input issuance and on-time settlement. Keep application First/Last, extraction and render return separate from queue availability. Mark an unobserved arrival boundary Unknown; do not infer it from the next rendered row. Delayed availability versus delayed dispatch remains unresolved on the closed original, so no specific P1 cadence or input code change is supported. Row 2 may diagnose the gap; accepted evidence still needs the unchanged credited workload and independent chronology review.
