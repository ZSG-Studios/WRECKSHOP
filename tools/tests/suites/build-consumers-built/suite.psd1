@{
    Name = 'build-consumers-built'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'artifacts-current'; File = 'cases/artifacts-current.ps1' }
        @{ Id = 'exports-built'; File = 'cases/exports-built.ps1' }
        @{ Id = 'no-build-paths'; File = 'cases/no-build-paths.ps1' }
        @{ Id = 'startup-catalog'; File = 'cases/startup-catalog.ps1' }
        @{ Id = 'startup-worker'; File = 'cases/startup-worker.ps1' }
        @{ Id = 'adapter-bytes'; File = 'cases/adapter-bytes.ps1' }
        @{ Id = 'validator-refuses'; File = 'cases/validator-refuses.ps1' }
    )
}
