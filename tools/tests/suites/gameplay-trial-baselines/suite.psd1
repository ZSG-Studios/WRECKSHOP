@{
    Name='gameplay-trial-baselines'
    Coordinator='run.ps1'
    Cases=@(
        @{ Id='zero-accepts-bound-original-baselines'; File='cases/zero-accepts-bound-original-baselines.ps1' }
        @{ Id='zero-malformed-a-baseline'; File='cases/zero-malformed-a-baseline.ps1' }
        @{ Id='zero-late-b-baseline'; File='cases/zero-late-b-baseline.ps1' }
        @{ Id='zero-wrong-initial-position-and-contacts'; File='cases/zero-wrong-initial-position-and-contacts.ps1' }
        @{ Id='zero-missing-b-registration'; File='cases/zero-missing-b-registration.ps1' }
        @{ Id='zero-missing-b-admission-tick'; File='cases/zero-missing-b-admission-tick.ps1' }
        @{ Id='zero-string-a-admission-tick'; File='cases/zero-string-a-admission-tick.ps1' }
        @{ Id='zero-late-b-admission'; File='cases/zero-late-b-admission.ps1' }
        @{ Id='zero-missing-a-admission'; File='cases/zero-missing-a-admission.ps1' }
        @{ Id='zero-b-first-snapshot-not-baseline'; File='cases/zero-b-first-snapshot-not-baseline.ps1' }
        @{ Id='zero-missing-a-snapshots'; File='cases/zero-missing-a-snapshots.ps1' }
        @{ Id='zero-wrong-b-baseline-line'; File='cases/zero-wrong-b-baseline-line.ps1' }
        @{ Id='zero-replacement-b-attempt'; File='cases/zero-replacement-b-attempt.ps1' }
        @{ Id='zero-wrong-a-process'; File='cases/zero-wrong-a-process.ps1' }
        @{ Id='zero-foreign-b-phase'; File='cases/zero-foreign-b-phase.ps1' }
        @{ Id='zero-wrong-body'; File='cases/zero-wrong-body.ps1' }
        @{ Id='zero-wrong-b-epoch'; File='cases/zero-wrong-b-epoch.ps1' }
        @{ Id='zero-b-admitted-after-baseline'; File='cases/zero-b-admitted-after-baseline.ps1' }
        @{ Id='zero-missed-a-deadline'; File='cases/zero-missed-a-deadline.ps1' }
        @{ Id='zero-wrong-b-publication-peer'; File='cases/zero-wrong-b-publication-peer.ps1' }
        @{ Id='zero-untyped-b-revision'; File='cases/zero-untyped-b-revision.ps1' }
        @{ Id='zero-wrong-b-position'; File='cases/zero-wrong-b-position.ps1' }
        @{ Id='zero-missing-a-owner-field'; File='cases/zero-missing-a-owner-field.ps1' }
        @{ Id='zero-b-publication-before-admission'; File='cases/zero-b-publication-before-admission.ps1' }
        @{ Id='impaired-accepts-bound-original-baselines'; File='cases/impaired-accepts-bound-original-baselines.ps1' }
        @{ Id='impaired-malformed-a-baseline'; File='cases/impaired-malformed-a-baseline.ps1' }
        @{ Id='impaired-late-b-baseline'; File='cases/impaired-late-b-baseline.ps1' }
        @{ Id='impaired-wrong-initial-position-and-contacts'; File='cases/impaired-wrong-initial-position-and-contacts.ps1' }
        @{ Id='impaired-missing-b-registration'; File='cases/impaired-missing-b-registration.ps1' }
        @{ Id='impaired-missing-b-admission-tick'; File='cases/impaired-missing-b-admission-tick.ps1' }
        @{ Id='impaired-string-a-admission-tick'; File='cases/impaired-string-a-admission-tick.ps1' }
        @{ Id='impaired-late-b-admission'; File='cases/impaired-late-b-admission.ps1' }
        @{ Id='impaired-missing-a-admission'; File='cases/impaired-missing-a-admission.ps1' }
        @{ Id='impaired-b-first-snapshot-not-baseline'; File='cases/impaired-b-first-snapshot-not-baseline.ps1' }
        @{ Id='impaired-missing-a-snapshots'; File='cases/impaired-missing-a-snapshots.ps1' }
        @{ Id='impaired-wrong-b-baseline-line'; File='cases/impaired-wrong-b-baseline-line.ps1' }
        @{ Id='impaired-replacement-b-attempt'; File='cases/impaired-replacement-b-attempt.ps1' }
        @{ Id='impaired-wrong-a-process'; File='cases/impaired-wrong-a-process.ps1' }
        @{ Id='impaired-foreign-b-phase'; File='cases/impaired-foreign-b-phase.ps1' }
        @{ Id='impaired-wrong-body'; File='cases/impaired-wrong-body.ps1' }
        @{ Id='impaired-wrong-b-epoch'; File='cases/impaired-wrong-b-epoch.ps1' }
        @{ Id='impaired-b-admitted-after-baseline'; File='cases/impaired-b-admitted-after-baseline.ps1' }
        @{ Id='impaired-missed-a-deadline'; File='cases/impaired-missed-a-deadline.ps1' }
        @{ Id='impaired-wrong-b-publication-peer'; File='cases/impaired-wrong-b-publication-peer.ps1' }
        @{ Id='impaired-untyped-b-revision'; File='cases/impaired-untyped-b-revision.ps1' }
        @{ Id='impaired-wrong-b-position'; File='cases/impaired-wrong-b-position.ps1' }
        @{ Id='impaired-missing-a-owner-field'; File='cases/impaired-missing-a-owner-field.ps1' }
        @{ Id='impaired-b-publication-before-admission'; File='cases/impaired-b-publication-before-admission.ps1' }
    )
}
