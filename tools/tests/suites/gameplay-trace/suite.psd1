@{
    Name = 'gameplay-trace'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id='disconnect-and-sparse-worker-restart'; File='cases/disconnect-and-sparse-worker-restart.ps1' }
        @{ Id='independent-disagreement-preserved'; File='cases/independent-disagreement-preserved.ps1' }
        @{ Id='baseline-replay-remains-visible'; File='cases/baseline-replay-remains-visible.ps1' }
        @{ Id='bounded-interruption-prefix-and-fresh-commit'; File='cases/bounded-interruption-prefix-and-fresh-commit.ps1' }
        @{ Id='launcher-and-sidecar-without-legacy-receipt'; File='cases/launcher-and-sidecar-without-legacy-receipt.ps1' }
        @{ Id='native-validator-copies-and-unchanged-state'; File='cases/native-validator-copies-and-unchanged-state.ps1' }
        @{ Id='full-native-timeout-retirement'; File='cases/full-native-timeout-retirement.ps1' }
        @{ Id='incomplete-collection'; File='cases/incomplete-collection.ps1' }
        @{ Id='wrong-client-attempt'; File='cases/wrong-client-attempt.ps1' }
        @{ Id='missing-worker-footer'; File='cases/missing-worker-footer.ps1' }
        @{ Id='wrong-worker-pid'; File='cases/wrong-worker-pid.ps1' }
        @{ Id='wrong-worker-tick'; File='cases/wrong-worker-tick.ps1' }
        @{ Id='missing-launcher-interruption-receipt'; File='cases/missing-launcher-interruption-receipt.ps1' }
        @{ Id='wrong-interrupted-child-exit'; File='cases/wrong-interrupted-child-exit.ps1' }
        @{ Id='uncommitted-prefix'; File='cases/uncommitted-prefix.ps1' }
        @{ Id='unproven-prefix-gap'; File='cases/unproven-prefix-gap.ps1' }
        @{ Id='missing-fresh-commit'; File='cases/missing-fresh-commit.ps1' }
        @{ Id='missing-complete-host-stop'; File='cases/missing-complete-host-stop.ps1' }
        @{ Id='missing-view-observation'; File='cases/missing-view-observation.ps1' }
        @{ Id='missing-peer-expiry'; File='cases/missing-peer-expiry.ps1' }
        @{ Id='missing-qualification-row'; File='cases/missing-qualification-row.ps1' }
        @{ Id='refused-already-exited'; File='cases/refused-already-exited.ps1' }
        @{ Id='qualification-wrong-requested-incarnation'; File='cases/qualification-wrong-requested-incarnation.ps1' }
        @{ Id='qualification-unrelated-tick'; File='cases/qualification-unrelated-tick.ps1' }
        @{ Id='qualification-wrong-exit'; File='cases/qualification-wrong-exit.ps1' }
        @{ Id='unrelated-qualification-in-normal-run'; File='cases/unrelated-qualification-in-normal-run.ps1' }
        @{ Id='launcher-recovery-cites-unrelated-row'; File='cases/launcher-recovery-cites-unrelated-row.ps1' }
        @{ Id='native-validator-arming-only'; File='cases/native-validator-arming-only.ps1' }
        @{ Id='native-control-receipt-scope'; File='cases/native-control-receipt-scope.ps1' }
        @{ Id='native-control-receipt-host'; File='cases/native-control-receipt-host.ps1' }
        @{ Id='native-validator-unproven-result'; File='cases/native-validator-unproven-result.ps1' }
        @{ Id='native-validator-unrelated-request'; File='cases/native-validator-unrelated-request.ps1' }
        @{ Id='native-validator-duplicate'; File='cases/native-validator-duplicate.ps1' }
        @{ Id='native-validator-authority-change'; File='cases/native-validator-authority-change.ps1' }
        @{ Id='native-validator-recipient-change'; File='cases/native-validator-recipient-change.ps1' }
        @{ Id='full-timeout-canonical-kind-mislabeled'; File='cases/full-timeout-canonical-kind-mislabeled.ps1' }
        @{ Id='full-timeout-canonical-omitted'; File='cases/full-timeout-canonical-omitted.ps1' }
        @{ Id='full-timeout-canonical-sample-duplicated'; File='cases/full-timeout-canonical-sample-duplicated.ps1' }
        @{ Id='full-timeout-canonical-alias-duplicates-predicate'; File='cases/full-timeout-canonical-alias-duplicates-predicate.ps1' }
        @{ Id='full-timeout-missing-native-retirement'; File='cases/full-timeout-missing-native-retirement.ps1' }
        @{ Id='full-timeout-missing-receipt'; File='cases/full-timeout-missing-receipt.ps1' }
        @{ Id='full-timeout-at-exclusive-cutoff'; File='cases/full-timeout-at-exclusive-cutoff.ps1' }
        @{ Id='full-timeout-unknown-kind'; File='cases/full-timeout-unknown-kind.ps1' }
        @{ Id='full-timeout-unknown-cause'; File='cases/full-timeout-unknown-cause.ps1' }
        @{ Id='full-timeout-missing-idle'; File='cases/full-timeout-missing-idle.ps1' }
        @{ Id='full-timeout-short-idle'; File='cases/full-timeout-short-idle.ps1' }
        @{ Id='full-timeout-duplicate-retirement'; File='cases/full-timeout-duplicate-retirement.ps1' }
        @{ Id='full-timeout-retired-before-admission'; File='cases/full-timeout-retired-before-admission.ps1' }
        @{ Id='full-timeout-replacement-before-retirement'; File='cases/full-timeout-replacement-before-retirement.ps1' }
        @{ Id='full-timeout-receipt-disagrees'; File='cases/full-timeout-receipt-disagrees.ps1' }
        @{ Id='full-timeout-reversed-b-admissions'; File='cases/full-timeout-reversed-b-admissions.ps1' }
        @{ Id='full-timeout-a-admitted-after-b'; File='cases/full-timeout-a-admitted-after-b.ps1' }
        @{ Id='full-timeout-late-prior-retirement'; File='cases/full-timeout-late-prior-retirement.ps1' }
        @{ Id='full-timeout-wrong-first-admission-ordinal'; File='cases/full-timeout-wrong-first-admission-ordinal.ps1' }
        @{ Id='full-timeout-wrong-launched-a-ordinal'; File='cases/full-timeout-wrong-launched-a-ordinal.ps1' }
        @{ Id='full-timeout-phase-disagrees'; File='cases/full-timeout-phase-disagrees.ps1' }
    )
}
