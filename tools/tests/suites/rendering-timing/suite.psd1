@{
    Name = 'rendering-timing'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'authority-timing'; File = 'cases/authority-timing.ps1' }
        @{ Id = 'client-timing'; File = 'cases/client-timing.ps1' }
    )
}
