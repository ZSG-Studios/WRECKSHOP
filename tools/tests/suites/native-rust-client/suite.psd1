@{
    Name = 'native-rust-client'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'frame-control-last-reader-sees-current-sample-and-reset-counts'; File = 'cases/frame-control-last-reader-sees-current-sample-and-reset-counts.ps1' }
        @{ Id = 'local-timeline-shift-preserves-input-cue-and-next-confirmation'; File = 'cases/local-timeline-shift-preserves-input-cue-and-next-confirmation.ps1' }
        @{ Id = 'changed-entity-or-identity-is-unavailable'; File = 'cases/changed-entity-or-identity-is-unavailable.ps1' }
        @{ Id = 'full-width-public-identity-and-conflict-are-bounded'; File = 'cases/full-width-public-identity-and-conflict-are-bounded.ps1' }
        @{ Id = 'original-connected-identity-is-observed-once'; File = 'cases/original-connected-identity-is-observed-once.ps1' }
        @{ Id = 'same-entity-reconnection-is-not-an-original-occurrence'; File = 'cases/same-entity-reconnection-is-not-an-original-occurrence.ps1' }
        @{ Id = 'candidates-wait-for-matching-hold-completion-and-successor'; File = 'cases/candidates-wait-for-matching-hold-completion-and-successor.ps1' }
        @{ Id = 'hold-completion-preserves-strict-pair-eligibility'; File = 'cases/hold-completion-preserves-strict-pair-eligibility.ps1' }
        @{ Id = 'lane-marks-only-real-transform-and-visibility-changes'; File = 'cases/lane-marks-only-real-transform-and-visibility-changes.ps1' }
        @{ Id = 'a-leaked-session-entity-is-counted'; File = 'cases/a-leaked-session-entity-is-counted.ps1' }
        @{ Id = 'a-task-cancelled-before-it-ran-counts-until-its-values-drop'; File = 'cases/a-task-cancelled-before-it-ran-counts-until-its-values-drop.ps1' }
        @{ Id = 'a-task-in-each-global-pool-is-found'; File = 'cases/a-task-in-each-global-pool-is-found.ps1' }
        @{ Id = 'a-task-that-ends-within-the-limit-passes'; File = 'cases/a-task-that-ends-within-the-limit-passes.ps1' }
        @{ Id = 'an-unfinished-main-thread-task-is-found'; File = 'cases/an-unfinished-main-thread-task-is-found.ps1' }
        @{ Id = 'an-unfinished-task-tied-to-a-worker-is-found'; File = 'cases/an-unfinished-task-tied-to-a-worker-is-found.ps1' }
        @{ Id = 'an-unfinished-thread-executor-task-is-found'; File = 'cases/an-unfinished-thread-executor-task-is-found.ps1' }
        @{ Id = 'an-unfinished-worker-task-is-found'; File = 'cases/an-unfinished-worker-task-is-found.ps1' }
        @{ Id = 'one-session-exists-while-open-and-none-after'; File = 'cases/one-session-exists-while-open-and-none-after.ps1' }
        @{ Id = 'session-is-entered-and-left-once'; File = 'cases/session-is-entered-and-left-once.ps1' }
        @{ Id = 'paired-stall-records-and-reconciles-tick-debt'; File = 'cases/paired-stall-records-and-reconciles-tick-debt.ps1' }
        @{ Id = 'stalled-writer-reports-lost-range-without-changing-outcomes'; File = 'cases/stalled-writer-reports-lost-range-without-changing-outcomes.ps1' }
        @{ Id = 'ambiguous-game-peer-row-contains-no-inferred-identity'; File = 'cases/ambiguous-game-peer-row-contains-no-inferred-identity.ps1' }
        @{ Id = 'committed-game-peer-row-preserves-full-width-identity'; File = 'cases/committed-game-peer-row-preserves-full-width-identity.ps1' }
        @{ Id = 'original-script-row-retains-host-digest-and-record-sequence'; File = 'cases/original-script-row-retains-host-digest-and-record-sequence.ps1' }
        @{ Id = 'accepted-directions-are-single-steps-clamped-at-both-ends'; File = 'cases/accepted-directions-are-single-steps-clamped-at-both-ends.ps1' }
        @{ Id = 'disabling-the-kinematic-static-pair-prevents-both-edges'; File = 'cases/disabling-the-kinematic-static-pair-prevents-both-edges.ps1' }
        @{ Id = 'lane-and-rapier-use-the-expected-sixty-hertz-period'; File = 'cases/lane-and-rapier-use-the-expected-sixty-hertz-period.ps1' }
        @{ Id = 'message-maintenance-clears-each-buffer-in-both-dimensions'; File = 'cases/message-maintenance-clears-each-buffer-in-both-dimensions.ps1' }
        @{ Id = 'registered-rapier-buffers-release-all-ten-thousand-crossings'; File = 'cases/registered-rapier-buffers-release-all-ten-thousand-crossings.ps1' }
        @{ Id = 'restoring-an-overlap-suppresses-entry-but-preserves-exit'; File = 'cases/restoring-an-overlap-suppresses-entry-but-preserves-exit.ps1' }
        @{ Id = 'sensor-edges-use-start-pose-before-the-committed-target'; File = 'cases/sensor-edges-use-start-pose-before-the-committed-target.ps1' }
        @{ Id = 'unregistered-rapier-buffers-retain-all-ten-thousand-crossings'; File = 'cases/unregistered-rapier-buffers-retain-all-ten-thousand-crossings.ps1' }
        @{ Id = 'physics-and-network-plugins-update-without-a-window-or-connection'; File = 'cases/physics-and-network-plugins-update-without-a-window-or-connection.ps1' }
    )
}
