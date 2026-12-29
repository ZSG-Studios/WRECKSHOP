@{
    Name = 'native-rust-server'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'cancellation-of-published-value-disposes-once'; File = 'cases/cancellation-of-published-value-disposes-once.ps1' }
        @{ Id = 'constructor-failure-is-delivered-once'; File = 'cases/constructor-failure-is-delivered-once.ps1' }
        @{ Id = 'disposer-panic-reports-aborted'; File = 'cases/disposer-panic-reports-aborted.ps1' }
        @{ Id = 'expiration-discards-late-value'; File = 'cases/expiration-discards-late-value.ps1' }
        @{ Id = 'pending-drop-observes-executor-exit-after-disposal'; File = 'cases/pending-drop-observes-executor-exit-after-disposal.ps1' }
        @{ Id = 'single-slot-stays-pending-and-claims-once'; File = 'cases/single-slot-stays-pending-and-claims-once.ps1' }
        @{ Id = 'authored-display-modes-switch-only-the-bound-fields'; File = 'cases/authored-display-modes-switch-only-the-bound-fields.ps1' }
        @{ Id = 'canonical-observation-is-not-changed-by-projection'; File = 'cases/canonical-observation-is-not-changed-by-projection.ps1' }
        @{ Id = 'hidden-contact-preserves-visible-player-state-and-genuine-cue'; File = 'cases/hidden-contact-preserves-visible-player-state-and-genuine-cue.ps1' }
        @{ Id = 'only-explicit-player-loses-position'; File = 'cases/only-explicit-player-loses-position.ps1' }
        @{ Id = 'ownership-never-retargets-the-bound-viewer'; File = 'cases/ownership-never-retargets-the-bound-viewer.ps1' }
        @{ Id = 'restoring-view-requires-an-actual-current-cue'; File = 'cases/restoring-view-requires-an-actual-current-cue.ps1' }
        @{ Id = 'unselected-ordinary-presentation-is-unchanged'; File = 'cases/unselected-ordinary-presentation-is-unchanged.ps1' }
        @{ Id = 'full-display-settings-writer-uses-retained-values-after-request-shadow-changes'; File = 'cases/full-display-settings-writer-uses-retained-values-after-request-shadow-changes.ps1' }
        @{ Id = 'cleanup-respects-single-deadline-and-keeps-late-results-separate'; File = 'cases/cleanup-respects-single-deadline-and-keeps-late-results-separate.ps1' }
        @{ Id = 'real-hold-preserves-new-arrivals-and-both-solves'; File = 'cases/real-hold-preserves-new-arrivals-and-both-solves.ps1' }
        @{ Id = 'rejects-origin-without-a-committed-tick'; File = 'cases/rejects-origin-without-a-committed-tick.ps1' }
        @{ Id = 'stalled-tick-recorder-preserves-committed-lane-and-solves'; File = 'cases/stalled-tick-recorder-preserves-committed-lane-and-solves.ps1' }
        @{ Id = 'startup-probe-captures-zero-fence-and-first-solve'; File = 'cases/startup-probe-captures-zero-fence-and-first-solve.ps1' }
        @{ Id = 'authored-display-steps-apply-only-at-the-exact-tick-in-order'; File = 'cases/authored-display-steps-apply-only-at-the-exact-tick-in-order.ps1' }
        @{ Id = 'full-display-acceptance-requires-original-native-sources-and-current-window'; File = 'cases/full-display-acceptance-requires-original-native-sources-and-current-window.ps1' }
        @{ Id = 'full-display-refuses-different-run-viewer-and-exclusive-fence'; File = 'cases/full-display-refuses-different-run-viewer-and-exclusive-fence.ps1' }
        @{ Id = 'full-display-schedules-only-at-the-authored-trigger-with-actual-prior-application'; File = 'cases/full-display-schedules-only-at-the-authored-trigger-with-actual-prior-application.ps1' }
        @{ Id = 'full-display-wake-and-application-survive-a-multi-tick-update'; File = 'cases/full-display-wake-and-application-survive-a-multi-tick-update.ps1' }
        @{ Id = 'live-clock-observes-one-actual-display-result-before-publish'; File = 'cases/live-clock-observes-one-actual-display-result-before-publish.ps1' }
        @{ Id = 'missed-application-is-observed-without-late-application-or-progression'; File = 'cases/missed-application-is-observed-without-late-application-or-progression.ps1' }
        @{ Id = 'ordinary-app-has-no-selected-display-resource'; File = 'cases/ordinary-app-has-no-selected-display-resource.ps1' }
        @{ Id = 'wrong-phase-duplicate-and-exclusive-boundary-are-refused'; File = 'cases/wrong-phase-duplicate-and-exclusive-boundary-are-refused.ps1' }
        @{ Id = 'authoritative-clock-admits-irregular-minute'; File = 'cases/authoritative-clock-admits-irregular-minute.ps1' }
        @{ Id = 'authoritative-clock-drains-stall-with-new-arrivals'; File = 'cases/authoritative-clock-drains-stall-with-new-arrivals.ps1' }
        @{ Id = 'cold-host-stays-idle-without-live-installation'; File = 'cases/cold-host-stays-idle-without-live-installation.ps1' }
        @{ Id = 'headless-host-catches-up-without-losing-ticks-and-closes-once'; File = 'cases/headless-host-catches-up-without-losing-ticks-and-closes-once.ps1' }
        @{ Id = 'operator-stop-requires-closed-session-transport-and-clean-worker'; File = 'cases/operator-stop-requires-closed-session-transport-and-clean-worker.ps1' }
        @{ Id = 'solo-pause-preserves-fraction-and-shared-clock-refuses-pause'; File = 'cases/solo-pause-preserves-fraction-and-shared-clock-refuses-pause.ps1' }
        @{ Id = 'stock-clock-misses-sixtieth-tick-after-stall'; File = 'cases/stock-clock-misses-sixtieth-tick-after-stall.ps1' }
        @{ Id = 'startup-probe-refusal-cleans-up-without-touching-pending-body'; File = 'cases/startup-probe-refusal-cleans-up-without-touching-pending-body.ps1' }
        @{ Id = 'headless-authority-solves-each-active-space-once-per-committed-tick'; File = 'cases/headless-authority-solves-each-active-space-once-per-committed-tick.ps1' }
        @{ Id = 'ambiguous-game-peer-row-contains-no-inferred-identity'; File = 'cases/ambiguous-game-peer-row-contains-no-inferred-identity.ps1' }
        @{ Id = 'committed-game-peer-row-preserves-full-width-identity'; File = 'cases/committed-game-peer-row-preserves-full-width-identity.ps1' }
        @{ Id = 'original-script-row-retains-host-digest-and-record-sequence'; File = 'cases/original-script-row-retains-host-digest-and-record-sequence.ps1' }
    )
}
