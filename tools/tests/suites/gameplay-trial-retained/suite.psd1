@{
    Name='gameplay-trial-retained'
    Coordinator='run.ps1'
    Cases=@(
        @{ Id='zero-matching-retained-finish'; File='cases/zero-matching-retained-finish.ps1' }
        @{ Id='zero-changed-kind'; File='cases/zero-changed-kind.ps1' }
        @{ Id='zero-changed-run'; File='cases/zero-changed-run.ps1' }
        @{ Id='zero-changed-session'; File='cases/zero-changed-session.ps1' }
        @{ Id='zero-changed-host-process'; File='cases/zero-changed-host-process.ps1' }
        @{ Id='zero-changed-mode'; File='cases/zero-changed-mode.ps1' }
        @{ Id='zero-changed-leg'; File='cases/zero-changed-leg.ps1' }
        @{ Id='zero-changed-tick'; File='cases/zero-changed-tick.ps1' }
        @{ Id='zero-changed-final-tick'; File='cases/zero-changed-final-tick.ps1' }
        @{ Id='zero-changed-source-sequence'; File='cases/zero-changed-source-sequence.ps1' }
        @{ Id='zero-changed-lane-commit-sequence'; File='cases/zero-changed-lane-commit-sequence.ps1' }
        @{ Id='zero-changed-result'; File='cases/zero-changed-result.ps1' }
        @{ Id='zero-missing-retained-finish'; File='cases/zero-missing-retained-finish.ps1' }
        @{ Id='impaired-matching-retained-finish'; File='cases/impaired-matching-retained-finish.ps1' }
        @{ Id='impaired-changed-kind'; File='cases/impaired-changed-kind.ps1' }
        @{ Id='impaired-changed-run'; File='cases/impaired-changed-run.ps1' }
        @{ Id='impaired-changed-session'; File='cases/impaired-changed-session.ps1' }
        @{ Id='impaired-changed-host-process'; File='cases/impaired-changed-host-process.ps1' }
        @{ Id='impaired-changed-mode'; File='cases/impaired-changed-mode.ps1' }
        @{ Id='impaired-changed-leg'; File='cases/impaired-changed-leg.ps1' }
        @{ Id='impaired-changed-tick'; File='cases/impaired-changed-tick.ps1' }
        @{ Id='impaired-changed-final-tick'; File='cases/impaired-changed-final-tick.ps1' }
        @{ Id='impaired-changed-source-sequence'; File='cases/impaired-changed-source-sequence.ps1' }
        @{ Id='impaired-changed-lane-commit-sequence'; File='cases/impaired-changed-lane-commit-sequence.ps1' }
        @{ Id='impaired-changed-result'; File='cases/impaired-changed-result.ps1' }
        @{ Id='impaired-missing-retained-finish'; File='cases/impaired-missing-retained-finish.ps1' }
    )
}
