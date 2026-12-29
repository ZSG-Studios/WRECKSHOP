@{
    Name='gameplay-trial-sources'
    Coordinator='run.ps1'
    Cases=@(
        @{ Id='refuse-missing-selected-host-finish'; File='cases/refuse-missing-selected-host-finish.ps1' }
        @{ Id='zero-setup-take-refused'; File='cases/zero-setup-take-refused.ps1' }
        @{ Id='zero-setup-take-missing-outcome'; File='cases/zero-setup-take-missing-outcome.ps1' }
        @{ Id='zero-setup-take-missing-confirmation'; File='cases/zero-setup-take-missing-confirmation.ps1' }
        @{ Id='zero-applied-motion-uses-selected-callback'; File='cases/zero-applied-motion-uses-selected-callback.ps1' }
        @{ Id='zero-reject-repeated-applied-request'; File='cases/zero-reject-repeated-applied-request.ps1' }
        @{ Id='zero-complete-host-and-recipient-coverage'; File='cases/zero-complete-host-and-recipient-coverage.ps1' }
        @{ Id='impaired-setup-take-refused'; File='cases/impaired-setup-take-refused.ps1' }
        @{ Id='impaired-setup-take-missing-outcome'; File='cases/impaired-setup-take-missing-outcome.ps1' }
        @{ Id='impaired-setup-take-missing-confirmation'; File='cases/impaired-setup-take-missing-confirmation.ps1' }
        @{ Id='impaired-applied-motion-uses-selected-callback'; File='cases/impaired-applied-motion-uses-selected-callback.ps1' }
        @{ Id='impaired-reject-repeated-applied-request'; File='cases/impaired-reject-repeated-applied-request.ps1' }
        @{ Id='impaired-complete-host-and-recipient-coverage'; File='cases/impaired-complete-host-and-recipient-coverage.ps1' }
        @{ Id='zero-reject-cross-leg-client-b-log'; File='cases/zero-reject-cross-leg-client-b-log.ps1' }
        @{ Id='zero-reject-missing-terminal-status'; File='cases/zero-reject-missing-terminal-status.ps1' }
        @{ Id='zero-reject-wrong-independent-callback'; File='cases/zero-reject-wrong-independent-callback.ps1' }
        @{ Id='retain-incomplete-ledger-lineage'; File='cases/retain-incomplete-ledger-lineage.ps1' }
        @{ Id='reject-missing-terminal-ledger'; File='cases/reject-missing-terminal-ledger.ps1' }
        @{ Id='zero-reject-missing-launch-descriptor'; File='cases/zero-reject-missing-launch-descriptor.ps1' }
        @{ Id='zero-reject-same-leg-other-role'; File='cases/zero-reject-same-leg-other-role.ps1' }
        @{ Id='zero-reject-other-leg-role'; File='cases/zero-reject-other-leg-role.ps1' }
        @{ Id='zero-reject-other-leg-independent-references'; File='cases/zero-reject-other-leg-independent-references.ps1' }
        @{ Id='zero-reject-missing-authority'; File='cases/zero-reject-missing-authority.ps1' }
        @{ Id='zero-worker-original-bytes-and-completions'; File='cases/zero-worker-original-bytes-and-completions.ps1' }
        @{ Id='zero-worker-missing-footer'; File='cases/zero-worker-missing-footer.ps1' }
        @{ Id='zero-worker-duplicate-footer'; File='cases/zero-worker-duplicate-footer.ps1' }
        @{ Id='zero-worker-midstream-footer'; File='cases/zero-worker-midstream-footer.ps1' }
        @{ Id='zero-worker-dropped-record'; File='cases/zero-worker-dropped-record.ps1' }
        @{ Id='zero-worker-wrong-total'; File='cases/zero-worker-wrong-total.ps1' }
        @{ Id='zero-worker-wrong-process-id'; File='cases/zero-worker-wrong-process-id.ps1' }
        @{ Id='zero-worker-sequence-gap'; File='cases/zero-worker-sequence-gap.ps1' }
        @{ Id='zero-worker-unterminated-footer'; File='cases/zero-worker-unterminated-footer.ps1' }
        @{ Id='zero-worker-stale-bytes'; File='cases/zero-worker-stale-bytes.ps1' }
        @{ Id='impaired-worker-original-bytes-and-completions'; File='cases/impaired-worker-original-bytes-and-completions.ps1' }
        @{ Id='impaired-worker-missing-footer'; File='cases/impaired-worker-missing-footer.ps1' }
        @{ Id='impaired-worker-duplicate-footer'; File='cases/impaired-worker-duplicate-footer.ps1' }
        @{ Id='impaired-worker-midstream-footer'; File='cases/impaired-worker-midstream-footer.ps1' }
        @{ Id='impaired-worker-dropped-record'; File='cases/impaired-worker-dropped-record.ps1' }
        @{ Id='impaired-worker-wrong-total'; File='cases/impaired-worker-wrong-total.ps1' }
        @{ Id='impaired-worker-wrong-process-id'; File='cases/impaired-worker-wrong-process-id.ps1' }
        @{ Id='impaired-worker-sequence-gap'; File='cases/impaired-worker-sequence-gap.ps1' }
        @{ Id='impaired-worker-unterminated-footer'; File='cases/impaired-worker-unterminated-footer.ps1' }
        @{ Id='impaired-worker-stale-bytes'; File='cases/impaired-worker-stale-bytes.ps1' }
    )
}
