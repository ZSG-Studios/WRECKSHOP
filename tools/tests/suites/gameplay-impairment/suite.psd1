@{
    Name = 'gameplay-impairment'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'identity'; File = 'cases/identity.ps1' }
        @{ Id = 'delay'; File = 'cases/delay.ps1' }
        @{ Id = 'loss'; File = 'cases/loss.ps1' }
        @{ Id = 'jitter'; File = 'cases/jitter.ps1' }
        @{ Id = 'duplicate'; File = 'cases/duplicate.ps1' }
        @{ Id = 'reorder'; File = 'cases/reorder.ps1' }
        @{ Id = 'combined'; File = 'cases/combined.ps1' }
        @{ Id = 'all-lost'; File = 'cases/all-lost.ps1' }
        @{ Id = 'repeat-and-loss-ledger'; File = 'cases/repeat-and-loss-ledger.ps1' }
        @{ Id = 'consumer-delivery'; File = 'cases/consumer-delivery.ps1' }
        @{ Id = 'empty'; File = 'cases/empty.ps1' }
        @{ Id = 'duplicate-input-id'; File = 'cases/duplicate-input-id.ps1' }
        @{ Id = 'invalid-input-id'; File = 'cases/invalid-input-id.ps1' }
        @{ Id = 'invalid-seed'; File = 'cases/invalid-seed.ps1' }
        @{ Id = 'invalid-threshold'; File = 'cases/invalid-threshold.ps1' }
        @{ Id = 'negative-delay'; File = 'cases/negative-delay.ps1' }
    )
}
