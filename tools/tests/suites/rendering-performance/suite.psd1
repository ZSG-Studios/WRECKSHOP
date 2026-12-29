@{
    Name = 'rendering-performance'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'baseline'; File = 'cases/baseline.ps1' }
        @{ Id = 'missing-footer'; File = 'cases/missing-footer.ps1' }
        @{ Id = 'reported-writer-gap'; File = 'cases/reported-writer-gap.ps1' }
        @{ Id = 'hidden-sequence-gap'; File = 'cases/hidden-sequence-gap.ps1' }
        @{ Id = 'wrong-process'; File = 'cases/wrong-process.ps1' }
        @{ Id = 'duplicate-frame'; File = 'cases/duplicate-frame.ps1' }
        @{ Id = 'missing-presentation'; File = 'cases/missing-presentation.ps1' }
        @{ Id = 'insufficient-input'; File = 'cases/insufficient-input.ps1' }
        @{ Id = 'latency-miss'; File = 'cases/latency-miss.ps1' }
        @{ Id = 'wrong-extent'; File = 'cases/wrong-extent.ps1' }
        @{ Id = 'boundary-debt'; File = 'cases/boundary-debt.ps1' }
        @{ Id = 'slow-authority'; File = 'cases/slow-authority.ps1' }
        @{ Id = 'headroom-miss'; File = 'cases/headroom-miss.ps1' }
        @{ Id = 'one-second-stall'; File = 'cases/one-second-stall.ps1' }
        @{ Id = 'exactly-99-percent'; File = 'cases/exactly-99-percent.ps1' }
        @{ Id = 'below-99-percent'; File = 'cases/below-99-percent.ps1' }
        @{ Id = 'unreviewed-gates'; File = 'cases/unreviewed-gates.ps1' }
        @{ Id = 'short-window'; File = 'cases/short-window.ps1' }
    )
}
