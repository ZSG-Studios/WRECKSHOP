@{
    Name = 'launch-trial-closure'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'prestart-ownership-wait'; File = 'cases/prestart-ownership-wait.ps1' }
        @{ Id = 'missing-managed-companion'; File = 'cases/missing-managed-companion.ps1' }
        @{ Id = 'missing-bound-companion'; File = 'cases/missing-bound-companion.ps1' }
        @{ Id = 'zero-closed-finish'; File = 'cases/zero-closed-finish.ps1' }
        @{ Id = 'live-recipient'; File = 'cases/live-recipient.ps1' }
        @{ Id = 'untyped-recipient-exit'; File = 'cases/untyped-recipient-exit.ps1' }
        @{ Id = 'prefix-without-footer'; File = 'cases/prefix-without-footer.ps1' }
        @{ Id = 'incomplete-final-line'; File = 'cases/incomplete-final-line.ps1' }
        @{ Id = 'impaired-closed-finish'; File = 'cases/impaired-closed-finish.ps1' }
        @{ Id = 'zero-original-baselines'; File = 'cases/zero-original-baselines.ps1' }
        @{ Id = 'impaired-original-baselines'; File = 'cases/impaired-original-baselines.ps1' }
        @{ Id = 'missing-original-phase'; File = 'cases/missing-original-phase.ps1' }
        @{ Id = 'duplicate-original-phase'; File = 'cases/duplicate-original-phase.ps1' }
        @{ Id = 'wrong-original-stdout-line'; File = 'cases/wrong-original-stdout-line.ps1' }
        @{ Id = 'replacement-attempt'; File = 'cases/replacement-attempt.ps1' }
        @{ Id = 'wrong-original-capture-header'; File = 'cases/wrong-original-capture-header.ps1' }
        @{ Id = 'ordinary-mode-has-no-selected-baselines'; File = 'cases/ordinary-mode-has-no-selected-baselines.ps1' }
        @{ Id = 'zero-positive-descriptor'; File = 'cases/zero-positive-descriptor.ps1' }
        @{ Id = 'zero-contradictory-host-sequence'; File = 'cases/zero-contradictory-host-sequence.ps1' }
        @{ Id = 'zero-typed-terminal-flag'; File = 'cases/zero-typed-terminal-flag.ps1' }
        @{ Id = 'zero-absent-original-b-baseline'; File = 'cases/zero-absent-original-b-baseline.ps1' }
        @{ Id = 'impaired-positive-descriptor'; File = 'cases/impaired-positive-descriptor.ps1' }
        @{ Id = 'impaired-contradictory-host-sequence'; File = 'cases/impaired-contradictory-host-sequence.ps1' }
        @{ Id = 'impaired-typed-terminal-flag'; File = 'cases/impaired-typed-terminal-flag.ps1' }
        @{ Id = 'impaired-absent-original-b-baseline'; File = 'cases/impaired-absent-original-b-baseline.ps1' }
        @{ Id = 'wrong-leg-file-substitution'; File = 'cases/wrong-leg-file-substitution.ps1' }
        @{ Id = 'wrong-leg-host-source'; File = 'cases/wrong-leg-host-source.ps1' }
        @{ Id = 'retained-launcher-changed-after-pin'; File = 'cases/retained-launcher-changed-after-pin.ps1' }
        @{ Id = 'array-wrapped-leg'; File = 'cases/array-wrapped-leg.ps1' }
    )
}
