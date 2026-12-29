@{
    Name='gameplay-trial-joint'
    Coordinator='run.ps1'
    Cases=@(
        @{ Id='zero-joins-finish-and-local-ledgers'; File='cases/zero-joins-finish-and-local-ledgers.ps1' }
        @{ Id='impaired-joins-finish-and-local-ledgers'; File='cases/impaired-joins-finish-and-local-ledgers.ps1' }
        @{ Id='zero-missing-final-tick'; File='cases/zero-missing-final-tick.ps1' }
        @{ Id='zero-wrong-final-tick'; File='cases/zero-wrong-final-tick.ps1' }
        @{ Id='zero-string-tick'; File='cases/zero-string-tick.ps1' }
        @{ Id='zero-missing-tick'; File='cases/zero-missing-tick.ps1' }
        @{ Id='zero-string-final-tick'; File='cases/zero-string-final-tick.ps1' }
        @{ Id='zero-early-finished'; File='cases/zero-early-finished.ps1' }
        @{ Id='zero-late-finished'; File='cases/zero-late-finished.ps1' }
        @{ Id='zero-missing-sequence'; File='cases/zero-missing-sequence.ps1' }
        @{ Id='zero-wrong-leg'; File='cases/zero-wrong-leg.ps1' }
        @{ Id='zero-unfinished'; File='cases/zero-unfinished.ps1' }
        @{ Id='zero-refused'; File='cases/zero-refused.ps1' }
        @{ Id='zero-lost'; File='cases/zero-lost.ps1' }
        @{ Id='zero-repeated'; File='cases/zero-repeated.ps1' }
        @{ Id='zero-missing-end'; File='cases/zero-missing-end.ps1' }
        @{ Id='zero-lost-passive-ledger'; File='cases/zero-lost-passive-ledger.ps1' }
        @{ Id='impaired-missing-final-tick'; File='cases/impaired-missing-final-tick.ps1' }
        @{ Id='impaired-wrong-final-tick'; File='cases/impaired-wrong-final-tick.ps1' }
        @{ Id='impaired-string-tick'; File='cases/impaired-string-tick.ps1' }
        @{ Id='impaired-missing-tick'; File='cases/impaired-missing-tick.ps1' }
        @{ Id='impaired-string-final-tick'; File='cases/impaired-string-final-tick.ps1' }
        @{ Id='impaired-early-finished'; File='cases/impaired-early-finished.ps1' }
        @{ Id='impaired-late-finished'; File='cases/impaired-late-finished.ps1' }
        @{ Id='impaired-missing-sequence'; File='cases/impaired-missing-sequence.ps1' }
        @{ Id='impaired-wrong-leg'; File='cases/impaired-wrong-leg.ps1' }
        @{ Id='impaired-unfinished'; File='cases/impaired-unfinished.ps1' }
        @{ Id='impaired-refused'; File='cases/impaired-refused.ps1' }
        @{ Id='impaired-lost'; File='cases/impaired-lost.ps1' }
        @{ Id='impaired-repeated'; File='cases/impaired-repeated.ps1' }
        @{ Id='impaired-missing-end'; File='cases/impaired-missing-end.ps1' }
        @{ Id='impaired-lost-passive-ledger'; File='cases/impaired-lost-passive-ledger.ps1' }
    )
}
