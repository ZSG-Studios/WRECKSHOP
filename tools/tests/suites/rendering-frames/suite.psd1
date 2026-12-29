@{
    Name = 'rendering-frames'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'blank-window'; File = 'cases/blank-window.ps1' }
        @{ Id = 'movement-window'; File = 'cases/movement-window.ps1' }
        @{ Id = 'contact-after-movement'; File = 'cases/contact-after-movement.ps1' }
        @{ Id = 'held-frame-pair'; File = 'cases/held-frame-pair.ps1' }
    )
}
