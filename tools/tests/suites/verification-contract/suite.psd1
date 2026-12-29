@{
    Name = 'verification-contract'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'ignore-nested-suite'; File = 'cases/ignore-nested-suite.ps1' }
        @{ Id = 'select-ordered-batch'; File = 'cases/select-ordered-batch.ps1' }
        @{ Id = 'missing-coordinator'; File = 'cases/missing-coordinator.ps1' }
        @{ Id = 'missing-case-file'; File = 'cases/missing-case-file.ps1' }
        @{ Id = 'wrong-suite-name'; File = 'cases/wrong-suite-name.ps1' }
        @{ Id = 'invalid-case-id'; File = 'cases/invalid-case-id.ps1' }
        @{ Id = 'escaping-case-id'; File = 'cases/escaping-case-id.ps1' }
        @{ Id = 'duplicate-case-id'; File = 'cases/duplicate-case-id.ps1' }
        @{ Id = 'duplicate-case-file'; File = 'cases/duplicate-case-file.ps1' }
        @{ Id = 'escaping-case-file'; File = 'cases/escaping-case-file.ps1' }
        @{ Id = 'escaping-coordinator'; File = 'cases/escaping-coordinator.ps1' }
        @{ Id = 'unknown-suite'; File = 'cases/unknown-suite.ps1' }
        @{ Id = 'unknown-case'; File = 'cases/unknown-case.ps1' }
        @{ Id = 'empty-selector'; File = 'cases/empty-selector.ps1' }
        @{ Id = 'duplicate-suite'; File = 'cases/duplicate-suite.ps1' }
        @{ Id = 'duplicate-selection'; File = 'cases/duplicate-selection.ps1' }
        @{ Id = 'overlapping-suite-first'; File = 'cases/overlapping-suite-first.ps1' }
        @{ Id = 'overlapping-case-first'; File = 'cases/overlapping-case-first.ps1' }
        @{ Id = 'wrapped-result'; File = 'cases/wrapped-result.ps1' }
        @{ Id = 'renamed-suite'; File = 'cases/renamed-suite.ps1' }
        @{ Id = 'renamed-case'; File = 'cases/renamed-case.ps1' }
        @{ Id = 'wrong-case-file'; File = 'cases/wrong-case-file.ps1' }
        @{ Id = 'missing-case'; File = 'cases/missing-case.ps1' }
        @{ Id = 'duplicate-case-row'; File = 'cases/duplicate-case-row.ps1' }
        @{ Id = 'unexpected-case'; File = 'cases/unexpected-case.ps1' }
        @{ Id = 'failed-suite'; File = 'cases/failed-suite.ps1' }
        @{ Id = 'failed-case'; File = 'cases/failed-case.ps1' }
        @{ Id = 'missing-status'; File = 'cases/missing-status.ps1' }
        @{ Id = 'wrapped-status'; File = 'cases/wrapped-status.ps1' }
        @{ Id = 'wrapped-case-status'; File = 'cases/wrapped-case-status.ps1' }
        @{ Id = 'wrapped-case-id'; File = 'cases/wrapped-case-id.ps1' }
        @{ Id = 'wrapped-case-file'; File = 'cases/wrapped-case-file.ps1' }
        @{ Id = 'focused-promoted'; File = 'cases/focused-promoted.ps1' }
        @{ Id = 'focused-wrong-case'; File = 'cases/focused-wrong-case.ps1' }
        @{ Id = 'focused-scalar-row'; File = 'cases/focused-scalar-row.ps1' }
        @{ Id = 'registration-coverage'; File = 'cases/registration-coverage.ps1' }
        @{ Id = 'unused-inputs'; File = 'cases/unused-inputs.ps1' }
        @{ Id = 'dispatch-focused'; File = 'cases/dispatch-focused.ps1' }
        @{ Id = 'dispatch-missing-verdict'; File = 'cases/dispatch-missing-verdict.ps1' }
        @{ Id = 'dispatch-duplicate-verdict'; File = 'cases/dispatch-duplicate-verdict.ps1' }
        @{ Id = 'dispatch-throw'; File = 'cases/dispatch-throw.ps1' }
        @{ Id = 'dispatch-false-status'; File = 'cases/dispatch-false-status.ps1' }
        @{ Id = 'dispatch-injected-verdict'; File = 'cases/dispatch-injected-verdict.ps1' }
        @{ Id = 'dispatch-nonzero-exit'; File = 'cases/dispatch-nonzero-exit.ps1' }
        @{ Id = 'dispatch-legacy-success'; File = 'cases/dispatch-legacy-success.ps1' }
        @{ Id = 'dispatch-legacy-failure'; File = 'cases/dispatch-legacy-failure.ps1' }
        @{ Id = 'batch-input-map'; File = 'cases/batch-input-map.ps1' }
        @{ Id = 'batch-partial-verdict'; File = 'cases/batch-partial-verdict.ps1' }
        @{ Id = 'batch-source-change'; File = 'cases/batch-source-change.ps1' }
        @{ Id = 'batch-repeated-suite'; File = 'cases/batch-repeated-suite.ps1' }
        @{ Id = 'coordinator-missing-verdict'; File = 'cases/coordinator-missing-verdict.ps1' }
        @{ Id = 'coordinator-duplicate-verdict'; File = 'cases/coordinator-duplicate-verdict.ps1' }
        @{ Id = 'coordinator-nonzero-exit'; File = 'cases/coordinator-nonzero-exit.ps1' }
        @{ Id = 'batch-cancel-between-entries'; File = 'cases/batch-cancel-between-entries.ps1' }
        @{ Id = 'batch-cancel-before-first'; File = 'cases/batch-cancel-before-first.ps1' }
        @{ Id = 'offline-propagation'; File = 'cases/offline-propagation.ps1' }
        @{ Id = 'batch-prior-source-change'; File = 'cases/batch-prior-source-change.ps1' }
        @{ Id = 'rust-expected-panic'; File = 'cases/rust-expected-panic.ps1' }
        @{ Id = 'rust-ignored-case'; File = 'cases/rust-ignored-case.ps1' }
        @{ Id = 'rust-misplaced-panic'; File = 'cases/rust-misplaced-panic.ps1' }
        @{ Id = 'rust-removed-panic'; File = 'cases/rust-removed-panic.ps1' }
    )
}
