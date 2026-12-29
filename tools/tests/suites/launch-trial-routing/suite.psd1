@{
    Name = 'launch-trial-routing'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'zero-route'; File = 'cases/zero-route.ps1' }
        @{ Id = 'impaired-route'; File = 'cases/impaired-route.ps1' }
        @{ Id = 'separate-mismatch'; File = 'cases/separate-mismatch.ps1' }
        @{ Id = 'ordinary-stage'; File = 'cases/ordinary-stage.ps1' }
        @{ Id = 'wrong-label'; File = 'cases/wrong-label.ps1' }
        @{ Id = 'label-collision'; File = 'cases/label-collision.ps1' }
        @{ Id = 'wrong-mode-case'; File = 'cases/wrong-mode-case.ps1' }
        @{ Id = 'cross-leg'; File = 'cases/cross-leg.ps1' }
        @{ Id = 'ordinary-client'; File = 'cases/ordinary-client.ps1' }
        @{ Id = 'ordinary-worker'; File = 'cases/ordinary-worker.ps1' }
        @{ Id = 'duplicate-role'; File = 'cases/duplicate-role.ps1' }
        @{ Id = 'missing-trial-selection'; File = 'cases/missing-trial-selection.ps1' }
        @{ Id = 'mismatch-schema-in-leg'; File = 'cases/mismatch-schema-in-leg.ps1' }
        @{ Id = 'wrong-final-offset'; File = 'cases/wrong-final-offset.ps1' }
    )
}
