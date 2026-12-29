@{
    Name = 'gameplay-compare'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id='accept-25-authority-and-44-recipient-samples'; File='cases/accept-25-authority-and-44-recipient-samples.ps1' }
        @{ Id='missing-b-entry-recipient'; File='cases/missing-b-entry-recipient.ps1' }
        @{ Id='duplicate-a-baseline-recipient'; File='cases/duplicate-a-baseline-recipient.ps1' }
        @{ Id='wrong-recipient-tick'; File='cases/wrong-recipient-tick.ps1' }
        @{ Id='cross-session-recipient'; File='cases/cross-session-recipient.ps1' }
        @{ Id='wrong-body'; File='cases/wrong-body.ps1' }
        @{ Id='wrong-epoch'; File='cases/wrong-epoch.ps1' }
        @{ Id='reused-clean-process'; File='cases/reused-clean-process.ps1' }
        @{ Id='aliased-clean-process'; File='cases/aliased-clean-process.ps1' }
        @{ Id='reused-process'; File='cases/reused-process.ps1' }
        @{ Id='hidden-position-leak'; File='cases/hidden-position-leak.ps1' }
        @{ Id='hidden-contact-cue'; File='cases/hidden-contact-cue.ps1' }
        @{ Id='wrong-owner'; File='cases/wrong-owner.ps1' }
        @{ Id='partial-effect'; File='cases/partial-effect.ps1' }
        @{ Id='wrong-recovery-step'; File='cases/wrong-recovery-step.ps1' }
        @{ Id='stale-movement-revision'; File='cases/stale-movement-revision.ps1' }
        @{ Id='rejoin-cue'; File='cases/rejoin-cue.ps1' }
        @{ Id='repeat-contact'; File='cases/repeat-contact.ps1' }
        @{ Id='string-body-revision'; File='cases/string-body-revision.ps1' }
        @{ Id='dropped-trace-records'; File='cases/dropped-trace-records.ps1' }
        @{ Id='missing-loss-accounting'; File='cases/missing-loss-accounting.ps1' }
        @{ Id='wrong-platform'; File='cases/wrong-platform.ps1' }
    )
}
