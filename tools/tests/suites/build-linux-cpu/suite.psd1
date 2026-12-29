@{
    Name = 'build-linux-cpu'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'role-graph'; File = 'cases/role-graph.ps1' }
        @{ Id = 'check-rust-worker'; File = 'cases/check-rust-worker.ps1' }
        @{ Id = 'startup-blank'; File = 'cases/startup-blank.ps1' }
    )
}
