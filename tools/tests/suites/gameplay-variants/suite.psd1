@{
    Name = 'gameplay-variants'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id='immediate-after-crash'; File='cases/immediate-after-crash.ps1' }
        @{ Id='concurrent-original-exits'; File='cases/concurrent-original-exits.ps1' }
        @{ Id='concurrent-original-cleans'; File='cases/concurrent-original-cleans.ps1' }
        @{ Id='late-presentation'; File='cases/late-presentation.ps1' }
        @{ Id='expired-replacement'; File='cases/expired-replacement.ps1' }
        @{ Id='missing-producer'; File='cases/missing-producer.ps1' }
        @{ Id='wrong-presentation-process'; File='cases/wrong-presentation-process.ps1' }
        @{ Id='wrong-registry-pin'; File='cases/wrong-registry-pin.ps1' }
        @{ Id='live-original-after-frame'; File='cases/live-original-after-frame.ps1' }
        @{ Id='crash-exit-before-replacement'; File='cases/crash-exit-before-replacement.ps1' }
        @{ Id='observer-missing-overlap'; File='cases/observer-missing-overlap.ps1' }
        @{ Id='observer-reversed-events'; File='cases/observer-reversed-events.ps1' }
        @{ Id='observer-equal-observation-times'; File='cases/observer-equal-observation-times.ps1' }
        @{ Id='observer-foreign-process'; File='cases/observer-foreign-process.ps1' }
        @{ Id='observer-foreign-frame'; File='cases/observer-foreign-frame.ps1' }
        @{ Id='observer-already-exited'; File='cases/observer-already-exited.ps1' }
        @{ Id='observer-unknown-lifetime'; File='cases/observer-unknown-lifetime.ps1' }
        @{ Id='observer-missing-crash-exit'; File='cases/observer-missing-crash-exit.ps1' }
        @{ Id='observer-reversed-crash-start'; File='cases/observer-reversed-crash-start.ps1' }
    )
}
