@{
    Name = 'build-cache'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'workspace-packer'; File = 'cases/workspace-packer.ps1' }
        @{ Id = 'steam-catalog'; File = 'cases/steam-catalog.ps1' }
        @{ Id = 'guest-tool-failure'; File = 'cases/guest-tool-failure.ps1' }
        @{ Id = 'managed-packer-inputs'; File = 'cases/managed-packer-inputs.ps1' }
        @{ Id = 'runtime-rename'; File = 'cases/runtime-rename.ps1' }
        @{ Id = 'index-only-diff'; File = 'cases/index-only-diff.ps1' }
        @{ Id = 'guest-wire-order'; File = 'cases/guest-wire-order.ps1' }
        @{ Id = 'guest-abi-inputs'; File = 'cases/guest-abi-inputs.ps1' }
    )
}
