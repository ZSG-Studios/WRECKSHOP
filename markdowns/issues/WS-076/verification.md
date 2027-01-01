# Verification

[Overview](README.md)

## 2027-01-01

BATCH-R2 passed offline (receipt `B06497D2`). On 2027-01-01 the exact current native case `full-display-schedules-only-at-the-authored-trigger-with-actual-prior-application` passed in the 196-case ordinary server run. The case source is `1B94C18250789B891DD4D0240F355D47B2EF1000BB9BFD8171AC6D371C4FAF61` and its receipt is `3E80D600F76AB4728677685DCD6EF928BA02AC664D72FA0B838682D75C482DFD`.

The remaining check is the existing credited ordinary FullDisplay run. After review of the current pins, applicable control and publication evidence, and the Stage 1 launch release, join each actual committed trigger to its application and the preceding application at the next trigger. The FullDisplay diagnostic can help diagnose a miss. Closing requires the credited original. Live result and closure reviewer are Unknown.

## 2027-01-01 P1 rendered-frame evidence review

Rehashed the retained First/1 leaf 3E80D600 for the exact authored-trigger and previous-application control. The current committed-tick scheduler in `game/server/sessions/presentation.rs` still matches F2819D05. A rendered client row can corroborate the effect, but it cannot prove the Host observed the authored trigger at the exact committed tick or that the previous application was complete before the next trigger. No additional offline repair was established.

On the eligible credited ordinary FullDisplay original, join each authored trigger to its actual committed Host tick, the matching application result and the preceding completed application at the next trigger. Preserve the original role, epoch, target and ordering in the same run, and use the matching recipient/readback only for the observed effect. Require the existing reviewed controls and publication evidence before release and independent review after closure. The diagnostic or an offline scheduler pass does not close the live timing gap.
