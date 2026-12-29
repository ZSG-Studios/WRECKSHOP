@{
    Name = 'gameplay-contact-denial'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'exact-12-targets-ordinary-lead'; File = 'cases/exact-12-targets-ordinary-lead.ps1' }
        @{ Id = 'complete-physical-and-fresh-cue'; File = 'cases/complete-physical-and-fresh-cue.ps1' }
        @{ Id = 'hold-repeat'; File = 'cases/hold-repeat.ps1' }
        @{ Id = 'exit-early'; File = 'cases/exit-early.ps1' }
        @{ Id = 'missing-final'; File = 'cases/missing-final.ps1' }
        @{ Id = 'missing-denied-read'; File = 'cases/missing-denied-read.ps1' }
        @{ Id = 'old-begin-cue'; File = 'cases/old-begin-cue.ps1' }
        @{ Id = 'missing-recipient'; File = 'cases/missing-recipient.ps1' }
        @{ Id = 'duplicate-source'; File = 'cases/duplicate-source.ps1' }
        @{ Id = 'coercion-authority-body'; File = 'cases/coercion-authority-body.ps1' }
        @{ Id = 'coercion-authority-owner'; File = 'cases/coercion-authority-owner.ps1' }
        @{ Id = 'coercion-authority-edge'; File = 'cases/coercion-authority-edge.ps1' }
        @{ Id = 'coercion-cue-role'; File = 'cases/coercion-cue-role.ps1' }
        @{ Id = 'coercion-cue-body'; File = 'cases/coercion-cue-body.ps1' }
        @{ Id = 'coercion-cue-begin'; File = 'cases/coercion-cue-begin.ps1' }
        @{ Id = 'coercion-denied-begin'; File = 'cases/coercion-denied-begin.ps1' }
        @{ Id = 'coercion-restored-begin'; File = 'cases/coercion-restored-begin.ps1' }
        @{ Id = 'projected-witness-roundtrip'; File = 'cases/projected-witness-roundtrip.ps1' }
        @{ Id = 'duplicate-witness-field'; File = 'cases/duplicate-witness-field.ps1' }
    )
}
