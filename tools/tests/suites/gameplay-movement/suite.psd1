@{
    Name = 'gameplay-movement'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id='five-movement-checkpoints'; File='cases/five-movement-checkpoints.ps1' }
        @{ Id='protocol-movement-checkpoints'; File='cases/protocol-movement-checkpoints.ps1' }
        @{ Id='six-lane-boundaries'; File='cases/six-lane-boundaries.ps1' }
        @{ Id='first-return-retirement'; File='cases/first-return-retirement.ps1' }
        @{ Id='early-entry-disagreement'; File='cases/early-entry-disagreement.ps1' }
        @{ Id='early-dwell-disagreement'; File='cases/early-dwell-disagreement.ps1' }
        @{ Id='lane-wrong-outward'; File='cases/lane-wrong-outward.ps1' }
        @{ Id='lane-wrong-snapshot'; File='cases/lane-wrong-snapshot.ps1' }
        @{ Id='first-return-no-retirement'; File='cases/first-return-no-retirement.ps1' }
        @{ Id='first-return-after-take'; File='cases/first-return-after-take.ps1' }
        @{ Id='first-return-stale-owner'; File='cases/first-return-stale-owner.ps1' }
        @{ Id='first-return-different-body'; File='cases/first-return-different-body.ps1' }
        @{ Id='first-return-duplicate-motion'; File='cases/first-return-duplicate-motion.ps1' }
        @{ Id='first-return-lagging-client'; File='cases/first-return-lagging-client.ps1' }
        @{ Id='first-return-extra-before-leave'; File='cases/first-return-extra-before-leave.ps1' }
    )
}
