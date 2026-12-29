@{
    Name = 'build-run-history'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'labeled-collisions'; File = 'cases/labeled-collisions.ps1' }
        @{ Id = 'retain-two-completions'; File = 'cases/retain-two-completions.ps1' }
        @{ Id = 'default-retention'; File = 'cases/default-retention.ps1' }
        @{ Id = 'subject-eligibility'; File = 'cases/subject-eligibility.ps1' }
        @{ Id = 'list-isolation'; File = 'cases/list-isolation.ps1' }
        @{ Id = 'stale-claims'; File = 'cases/stale-claims.ps1' }
        @{ Id = 'terminal-receipts'; File = 'cases/terminal-receipts.ps1' }
        @{ Id = 'missing-start-signal'; File = 'cases/missing-start-signal.ps1' }
        @{ Id = 'concurrent-claims'; File = 'cases/concurrent-claims.ps1' }
    )
}
