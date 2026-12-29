@{
    Name = 'gameplay-observations'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'matched-process-attempts'; File = 'cases/matched-process-attempts.ps1' }
        @{ Id = 'preserve-recipient-disagreement'; File = 'cases/preserve-recipient-disagreement.ps1' }
        @{ Id = 'missing-recipient'; File = 'cases/missing-recipient.ps1' }
        @{ Id = 'duplicate-recipient'; File = 'cases/duplicate-recipient.ps1' }
        @{ Id = 'wrong-tick'; File = 'cases/wrong-tick.ps1' }
        @{ Id = 'missing-cues'; File = 'cases/missing-cues.ps1' }
        @{ Id = 'dropped'; File = 'cases/dropped.ps1' }
        @{ Id = 'different-run'; File = 'cases/different-run.ps1' }
        @{ Id = 'wrong-worker-tick'; File = 'cases/wrong-worker-tick.ps1' }
        @{ Id = 'missing-worker'; File = 'cases/missing-worker.ps1' }
        @{ Id = 'wrong-crash-process'; File = 'cases/wrong-crash-process.ps1' }
        @{ Id = 'wrong-clean-process'; File = 'cases/wrong-clean-process.ps1' }
        @{ Id = 'wrong-clean-epoch'; File = 'cases/wrong-clean-epoch.ps1' }
        @{ Id = 'reused-clean-process'; File = 'cases/reused-clean-process.ps1' }
        @{ Id = 'missing-clean-trace'; File = 'cases/missing-clean-trace.ps1' }
        @{ Id = 'different-host-row-session'; File = 'cases/different-host-row-session.ps1' }
    )
}
