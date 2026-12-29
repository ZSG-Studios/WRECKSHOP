@{
    Name = 'build-validation-lifecycle'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'template-filenames'; File = 'cases/template-filenames.ps1' }
        @{ Id = 'malformed-recovery'; File = 'cases/malformed-recovery.ps1' }
        @{ Id = 'reserved-labels'; File = 'cases/reserved-labels.ps1' }
        @{ Id = 'disjoint-allocations'; File = 'cases/disjoint-allocations.ps1' }
        @{ Id = 'last-consumer'; File = 'cases/last-consumer.ps1' }
        @{ Id = 'caller-module-path'; File = 'cases/caller-module-path.ps1' }
        @{ Id = 'early-setup-failure'; File = 'cases/early-setup-failure.ps1' }
        @{ Id = 'interrupted-recovery'; File = 'cases/interrupted-recovery.ps1' }
        @{ Id = 'preview-retention'; File = 'cases/preview-retention.ps1' }
        @{ Id = 'linked-exclusions'; File = 'cases/linked-exclusions.ps1' }
        @{ Id = 'metadata-inventory'; File = 'cases/metadata-inventory.ps1' }
        @{ Id = 'capacity-budget'; File = 'cases/capacity-budget.ps1' }
        @{ Id = 'retained-failure'; File = 'cases/retained-failure.ps1' }
        @{ Id = 'concurrent-duplicate'; File = 'cases/concurrent-duplicate.ps1' }
        @{ Id = 'hardlink-order'; File = 'cases/hardlink-order.ps1' }
        @{ Id = 'admission-recheck'; File = 'cases/admission-recheck.ps1' }
    )
}
