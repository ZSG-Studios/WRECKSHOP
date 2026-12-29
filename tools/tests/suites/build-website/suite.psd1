@{
    Name = 'build-website'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'homepage'; File = 'cases/homepage.ps1' }
        @{ Id = 'rust-guide'; File = 'cases/rust-guide.ps1' }
        @{ Id = 'search-index'; File = 'cases/search-index.ps1' }
        @{ Id = 'missing-lock-receipt'; File = 'cases/missing-lock-receipt.ps1' }
    )
}
