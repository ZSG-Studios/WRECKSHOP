@{
    Name = 'launch-terminal'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'startup-stop-preserves-failure'; File = 'cases/startup-stop-preserves-failure.ps1' }
        @{ Id = 'stream-disposal-continues'; File = 'cases/stream-disposal-continues.ps1' }
        @{ Id = 'image-disposal-withholds-release'; File = 'cases/image-disposal-withholds-release.ps1' }
        @{ Id = 'finalizer-throw-withholds-release'; File = 'cases/finalizer-throw-withholds-release.ps1' }
        @{ Id = 'clean-teardown'; File = 'cases/clean-teardown.ps1' }
        @{ Id = 'manifest-failure-preserves-primary'; File = 'cases/manifest-failure-preserves-primary.ps1' }
        @{ Id = 'receipt-failure-preserves-primary'; File = 'cases/receipt-failure-preserves-primary.ps1' }
        @{ Id = 'receipt-downgrade'; File = 'cases/receipt-downgrade.ps1' }
        @{ Id = 'clean-publication'; File = 'cases/clean-publication.ps1' }
    )
}
