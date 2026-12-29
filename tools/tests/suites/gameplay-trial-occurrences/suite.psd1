@{
    Name='gameplay-trial-occurrences'
    Coordinator='run.ps1'
    Cases=@(
        @{ Id='zero-reconciles-originals-retry-and-copies'; File='cases/zero-reconciles-originals-retry-and-copies.ps1' }
        @{ Id='impaired-reconciles-originals-retry-and-copies'; File='cases/impaired-reconciles-originals-retry-and-copies.ps1' }
        @{ Id='impaired-missing-selected-finish'; File='cases/impaired-missing-selected-finish.ps1' }
        @{ Id='impaired-ordinary-stop-substitution'; File='cases/impaired-ordinary-stop-substitution.ps1' }
        @{ Id='impaired-no-delivery-observation'; File='cases/impaired-no-delivery-observation.ps1' }
        @{ Id='impaired-raw-from-known-failed-append'; File='cases/impaired-raw-from-known-failed-append.ps1' }
        @{ Id='impaired-unknown-local-outcome'; File='cases/impaired-unknown-local-outcome.ps1' }
        @{ Id='impaired-pending-completion'; File='cases/impaired-pending-completion.ps1' }
        @{ Id='impaired-copy-substituted-with-retry'; File='cases/impaired-copy-substituted-with-retry.ps1' }
        @{ Id='impaired-missing-final-b'; File='cases/impaired-missing-final-b.ps1' }
    )
}
