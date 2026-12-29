@{
    Name = 'gameplay-replacement'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id='concurrent-matched-observations'; File='cases/concurrent-matched-observations.ps1' }
        @{ Id='readback-before-complete-authority-row'; File='cases/readback-before-complete-authority-row.ps1' }
        @{ Id='immediate-replacement-after-append'; File='cases/immediate-replacement-after-append.ps1' }
        @{ Id='extraction-only'; File='cases/extraction-only.ps1' }
        @{ Id='missing-observed-expiry'; File='cases/missing-observed-expiry.ps1' }
        @{ Id='client-process-mismatch'; File='cases/client-process-mismatch.ps1' }
        @{ Id='host-session-mismatch'; File='cases/host-session-mismatch.ps1' }
        @{ Id='unrelated-readback-frame'; File='cases/unrelated-readback-frame.ps1' }
        @{ Id='replacement-epoch-mismatch'; File='cases/replacement-epoch-mismatch.ps1' }
        @{ Id='deadline-equality'; File='cases/deadline-equality.ps1' }
        @{ Id='before-retirement'; File='cases/before-retirement.ps1' }
        @{ Id='wrong-player'; File='cases/wrong-player.ps1' }
        @{ Id='timeout-is-not-replacement'; File='cases/timeout-is-not-replacement.ps1' }
        @{ Id='dropped-authority-row'; File='cases/dropped-authority-row.ps1' }
        @{ Id='unqualified-authority-footer'; File='cases/unqualified-authority-footer.ps1' }
        @{ Id='native-proof-after-footer'; File='cases/native-proof-after-footer.ps1' }
        @{ Id='missing-retirement-point'; File='cases/missing-retirement-point.ps1' }
        @{ Id='missing-admission-point'; File='cases/missing-admission-point.ps1' }
        @{ Id='legacy-expiry-substitution'; File='cases/legacy-expiry-substitution.ps1' }
        @{ Id='wrong-retirement-reference'; File='cases/wrong-retirement-reference.ps1' }
        @{ Id='foreign-clock-epoch'; File='cases/foreign-clock-epoch.ps1' }
        @{ Id='disabled-timer'; File='cases/disabled-timer.ps1' }
        @{ Id='retirement-at-deadline'; File='cases/retirement-at-deadline.ps1' }
        @{ Id='timing-accepted'; File='cases/timing-accepted.ps1' }
        @{ Id='timing-missing-frame'; File='cases/timing-missing-frame.ps1' }
        @{ Id='timing-malformed-sequence'; File='cases/timing-malformed-sequence.ps1' }
        @{ Id='timing-missing-header'; File='cases/timing-missing-header.ps1' }
        @{ Id='timing-header-only'; File='cases/timing-header-only.ps1' }
    )
}
