@{
    Name = 'native-abi'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'guest-inventory'; File = 'cases/guest-inventory.ps1' }
        @{ Id = 'guest-wire-order'; File = 'cases/guest-wire-order.ps1' }
        @{ Id = 'guest-recovery-totals'; File = 'cases/guest-recovery-totals.ps1' }
        @{ Id = 'guest-terminal'; File = 'cases/guest-terminal.ps1' }
        @{ Id = 'worker-unit-tests'; File = 'cases/worker-unit-tests.ps1' }
        @{ Id = 'worker-case-coverage'; File = 'cases/worker-case-coverage.ps1' }
    )
}
