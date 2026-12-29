@{
    Name = 'gameplay-rejoin'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id='admission-at-deadline'; File='cases/admission-at-deadline.ps1' }
        @{ Id='timeout-instead-of-replacement'; File='cases/timeout-instead-of-replacement.ps1' }
        @{ Id='clean-exit-in-crash-proof'; File='cases/clean-exit-in-crash-proof.ps1' }
        @{ Id='overlap-after-exit'; File='cases/overlap-after-exit.ps1' }
        @{ Id='attempt-after-exit'; File='cases/attempt-after-exit.ps1' }
        @{ Id='reused-original-process'; File='cases/reused-original-process.ps1' }
        @{ Id='changed-replacement-player'; File='cases/changed-replacement-player.ps1' }
        @{ Id='foreign-retirement-host'; File='cases/foreign-retirement-host.ps1' }
        @{ Id='late-retirement-sequence'; File='cases/late-retirement-sequence.ps1' }
        @{ Id='historical-baseline-cue'; File='cases/historical-baseline-cue.ps1' }
        @{ Id='stale-baseline-owner'; File='cases/stale-baseline-owner.ps1' }
        @{ Id='gap-in-motion-window'; File='cases/gap-in-motion-window.ps1' }
        @{ Id='duplicate-generation-effect'; File='cases/duplicate-generation-effect.ps1' }
        @{ Id='stale-motion-generation'; File='cases/stale-motion-generation.ps1' }
        @{ Id='wrong-snapshot-schema'; File='cases/wrong-snapshot-schema.ps1' }
        @{ Id='foreign-native-process'; File='cases/foreign-native-process.ps1' }
        @{ Id='substituted-retirement-ref'; File='cases/substituted-retirement-ref.ps1' }
        @{ Id='absent-native-point'; File='cases/absent-native-point.ps1' }
        @{ Id='substituted-deadline-bits'; File='cases/substituted-deadline-bits.ps1' }
        @{ Id='foreign-clock-epoch'; File='cases/foreign-clock-epoch.ps1' }
        @{ Id='changed-native-admission-tick'; File='cases/changed-native-admission-tick.ps1' }
        @{ Id='both-events-at-deadline'; File='cases/both-events-at-deadline.ps1' }
        @{ Id='crash-rejoin-inside-timeout'; File='cases/crash-rejoin-inside-timeout.ps1' }
        @{ Id='concurrent-same-player'; File='cases/concurrent-same-player.ps1' }
        @{ Id='latest-confirmation-at-dispatch'; File='cases/latest-confirmation-at-dispatch.ps1' }
        @{ Id='physical-begin-before-cue'; File='cases/physical-begin-before-cue.ps1' }
        @{ Id='first-eligible-confirmation'; File='cases/first-eligible-confirmation.ps1' }
        @{ Id='last-confirmation-before-target'; File='cases/last-confirmation-before-target.ps1' }
        @{ Id='before-first-eligible-confirmation'; File='cases/before-first-eligible-confirmation.ps1' }
        @{ Id='confirmed-at-target'; File='cases/confirmed-at-target.ps1' }
        @{ Id='confirmed-after-target'; File='cases/confirmed-after-target.ps1' }
        @{ Id='missing-replacement-motion'; File='cases/missing-replacement-motion.ps1' }
        @{ Id='receipt-complete-crash'; File='cases/receipt-complete-crash.ps1' }
        @{ Id='receipt-complete-concurrent'; File='cases/receipt-complete-concurrent.ps1' }
        @{ Id='receipt-incomplete-collection'; File='cases/receipt-incomplete-collection.ps1' }
        @{ Id='receipt-changed-terminal-bytes'; File='cases/receipt-changed-terminal-bytes.ps1' }
        @{ Id='receipt-wrong-collection-journal-pin'; File='cases/receipt-wrong-collection-journal-pin.ps1' }
        @{ Id='receipt-wrong-normalized-run'; File='cases/receipt-wrong-normalized-run.ps1' }
        @{ Id='receipt-replayed-cue'; File='cases/receipt-replayed-cue.ps1' }
        @{ Id='receipt-wrong-recipient-owner'; File='cases/receipt-wrong-recipient-owner.ps1' }
    )
}
