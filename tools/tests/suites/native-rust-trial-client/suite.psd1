@{
    Name = 'native-rust-trial-client'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'incomplete-segment-leaves-app-unselected'; File = 'cases/incomplete-segment-leaves-app-unselected.ps1' }
        @{ Id = 'actual-callback-with-missing-lineage-remains-distinct'; File = 'cases/actual-callback-with-missing-lineage-remains-distinct.ps1' }
        @{ Id = 'actual-retry-cannot-become-an-authored-source'; File = 'cases/actual-retry-cannot-become-an-authored-source.ps1' }
        @{ Id = 'both-local-legs-account-genuine-supplied-phase-facts'; File = 'cases/both-local-legs-account-genuine-supplied-phase-facts.ps1' }
        @{ Id = 'one-tick-short-is-incomplete'; File = 'cases/one-tick-short-is-incomplete.ps1' }
        @{ Id = 'raw-classification-must-match-carrier-even-before-source'; File = 'cases/raw-classification-must-match-carrier-even-before-source.ps1' }
        @{ Id = 'repeated-projection-preserves-each-real-occurrence'; File = 'cases/repeated-projection-preserves-each-real-occurrence.ps1' }
        @{ Id = 'setup-and-unavailable-motion-remain-distinct'; File = 'cases/setup-and-unavailable-motion-remain-distinct.ps1' }
        @{ Id = 'collect-order-has-a-separate-history-and-preserves-a-gap'; File = 'cases/collect-order-has-a-separate-history-and-preserves-a-gap.ps1' }
        @{ Id = 'missed-original-cannot-be-relabelled-as-copy'; File = 'cases/missed-original-cannot-be-relabelled-as-copy.ps1' }
        @{ Id = 'two-frozen-release-lists-preserve-the-owned-context'; File = 'cases/two-frozen-release-lists-preserve-the-owned-context.ps1' }
        @{ Id = 'unavailable-observation-still-dispatches-once'; File = 'cases/unavailable-observation-still-dispatches-once.ps1' }
        @{ Id = 'borrowed-callback-cannot-close-an-unobserved-append'; File = 'cases/borrowed-callback-cannot-close-an-unobserved-append.ps1' }
        @{ Id = 'failed-formation-preserves-the-unpaired-action'; File = 'cases/failed-formation-preserves-the-unpaired-action.ps1' }
        @{ Id = 'five-unsettled-offers-fit-and-excess-preserves-the-action'; File = 'cases/five-unsettled-offers-fit-and-excess-preserves-the-action.ps1' }
        @{ Id = 'full-ledger-preserves-retry-without-reusing-the-first-pair'; File = 'cases/full-ledger-preserves-retry-without-reusing-the-first-pair.ps1' }
        @{ Id = 'mismatched-formation-never-labels-another-action'; File = 'cases/mismatched-formation-never-labels-another-action.ps1' }
        @{ Id = 'missing-and-unsuccessful-callbacks-are-distinct'; File = 'cases/missing-and-unsuccessful-callbacks-are-distinct.ps1' }
        @{ Id = 'owned-copy-keeps-pair-and-retry-gets-a-new-occurrence'; File = 'cases/owned-copy-keeps-pair-and-retry-gets-a-new-occurrence.ps1' }
        @{ Id = 'retry-without-an-original-invocation-is-never-promoted'; File = 'cases/retry-without-an-original-invocation-is-never-promoted.ps1' }
        @{ Id = 'source-labels-survive-reversed-observation-and-owned-copies'; File = 'cases/source-labels-survive-reversed-observation-and-owned-copies.ps1' }
        @{ Id = 'eligibility-and-targets-keep-the-original-coordinates'; File = 'cases/eligibility-and-targets-keep-the-original-coordinates.ps1' }
        @{ Id = 'impaired-timeline-keeps-the-drop-inversion-and-ordered-tie'; File = 'cases/impaired-timeline-keeps-the-drop-inversion-and-ordered-tie.ps1' }
        @{ Id = 'zero-timeline-retains-and-releases-each-original-at-its-source-slot'; File = 'cases/zero-timeline-retains-and-releases-each-original-at-its-source-slot.ps1' }
        @{ Id = 'late-source-cannot-be-relabelled'; File = 'cases/late-source-cannot-be-relabelled.ps1' }
        @{ Id = 'missing-pair-does-not-supply-lineage-or-change-input'; File = 'cases/missing-pair-does-not-supply-lineage-or-change-input.ps1' }
        @{ Id = 'observed-cancelled-unreleased-is-preserved-without-synthetic-collect'; File = 'cases/observed-cancelled-unreleased-is-preserved-without-synthetic-collect.ps1' }
        @{ Id = 'retry-cannot-replace-authored-copy'; File = 'cases/retry-cannot-replace-authored-copy.ps1' }
        @{ Id = 'tied-release-order-and-distinct-collect-are-required'; File = 'cases/tied-release-order-and-distinct-collect-are-required.ps1' }
        @{ Id = 'zero-keeps-five-genuine-source-pairs'; File = 'cases/zero-keeps-five-genuine-source-pairs.ps1' }
    )
}
