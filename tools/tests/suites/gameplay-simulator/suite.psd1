@{
    Name = 'gameplay-simulator'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'unit-identity-and-empty'; File = 'cases/unit-identity-and-empty.ps1' }
        @{ Id = 'unit-fixed-seed-and-tie-order'; File = 'cases/unit-fixed-seed-and-tie-order.ps1' }
        @{ Id = 'unit-total-loss-leaves-decisions-and-no-deliveries'; File = 'cases/unit-total-loss-leaves-decisions-and-no-deliveries.ps1' }
        @{ Id = 'unit-invalid-configuration-and-duplicate-ids'; File = 'cases/unit-invalid-configuration-and-duplicate-ids.ps1' }
        @{ Id = 'unit-duplicate-refusal'; File = 'cases/unit-duplicate-refusal.ps1' }
        @{ Id = 'identity'; File = 'cases/identity.ps1' }
        @{ Id = 'baseline-witness'; File = 'cases/baseline-witness.ps1' }
        @{ Id = 'seeded-witness'; File = 'cases/seeded-witness.ps1' }
        @{ Id = 'unsupported-command-refusal'; File = 'cases/unsupported-command-refusal.ps1' }
        @{ Id = 'reject-wrapped-report'; File = 'cases/reject-wrapped-report.ps1' }
        @{ Id = 'reject-missing-newline'; File = 'cases/reject-missing-newline.ps1' }
        @{ Id = 'reject-wrapped-config'; File = 'cases/reject-wrapped-config.ps1' }
    )
}
