@{
    Name = 'gameplay-contact-encounter'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'restored-three-row-projection'; File = 'cases/restored-three-row-projection.ps1' }
        @{ Id = 'cue-missing'; File = 'cases/cue-missing.ps1' }
        @{ Id = 'cue-duplicate'; File = 'cases/cue-duplicate.ps1' }
        @{ Id = 'cue-late'; File = 'cases/cue-late.ps1' }
        @{ Id = 'cue-early'; File = 'cases/cue-early.ps1' }
        @{ Id = 'cue-wrong-id'; File = 'cases/cue-wrong-id.ps1' }
        @{ Id = 'cue-wrong-tick'; File = 'cases/cue-wrong-tick.ps1' }
        @{ Id = 'cue-old-begin'; File = 'cases/cue-old-begin.ps1' }
        @{ Id = 'cue-wrong-body'; File = 'cases/cue-wrong-body.ps1' }
        @{ Id = 'cue-wrong-ref'; File = 'cases/cue-wrong-ref.ps1' }
        @{ Id = 'cue-replacement'; File = 'cases/cue-replacement.ps1' }
        @{ Id = 'cue-foreign'; File = 'cases/cue-foreign.ps1' }
        @{ Id = 'cue-alias'; File = 'cases/cue-alias.ps1' }
        @{ Id = 'cue-epoch'; File = 'cases/cue-epoch.ps1' }
        @{ Id = 'cue-wrong-publication'; File = 'cases/cue-wrong-publication.ps1' }
        @{ Id = 'cue-missing-publication'; File = 'cases/cue-missing-publication.ps1' }
        @{ Id = 'cue-duplicate-host'; File = 'cases/cue-duplicate-host.ps1' }
        @{ Id = 'cue-unlinked'; File = 'cases/cue-unlinked.ps1' }
        @{ Id = 'cue-string-id'; File = 'cases/cue-string-id.ps1' }
        @{ Id = 'physical-contact-to-cue-publications'; File = 'cases/physical-contact-to-cue-publications.ps1' }
        @{ Id = 'composed-original-contact-encounter'; File = 'cases/composed-original-contact-encounter.ps1' }
        @{ Id = 'composed-no-external-evidence'; File = 'cases/composed-no-external-evidence.ps1' }
        @{ Id = 'composed-cross-session'; File = 'cases/composed-cross-session.ps1' }
        @{ Id = 'composed-cross-epoch-baseline'; File = 'cases/composed-cross-epoch-baseline.ps1' }
        @{ Id = 'composed-missing-original-b-cue'; File = 'cases/composed-missing-original-b-cue.ps1' }
        @{ Id = 'same-tick-baseline-without-causal-witness-refused'; File = 'cases/same-tick-baseline-without-causal-witness-refused.ps1' }
        @{ Id = 'causal-ordinal-equality-refused'; File = 'cases/causal-ordinal-equality-refused.ps1' }
        @{ Id = 'late-original-baseline-refused'; File = 'cases/late-original-baseline-refused.ps1' }
        @{ Id = 'missing-original-baseline-ordinal-refused'; File = 'cases/missing-original-baseline-ordinal-refused.ps1' }
        @{ Id = 'crossed-original-baseline-refused'; File = 'cases/crossed-original-baseline-refused.ps1' }
        @{ Id = 'unrelated-order-source-refused'; File = 'cases/unrelated-order-source-refused.ps1' }
        @{ Id = 'original-missing-host-stop'; File = 'cases/original-missing-host-stop.ps1' }
        @{ Id = 'original-missing-footer'; File = 'cases/original-missing-footer.ps1' }
        @{ Id = 'original-missing-external-evidence'; File = 'cases/original-missing-external-evidence.ps1' }
        @{ Id = 'original-missing-coverage'; File = 'cases/original-missing-coverage.ps1' }
        @{ Id = 'original-wrong-begin'; File = 'cases/original-wrong-begin.ps1' }
        @{ Id = 'original-wrong-publication-peer'; File = 'cases/original-wrong-publication-peer.ps1' }
        @{ Id = 'original-wrong-client-process'; File = 'cases/original-wrong-client-process.ps1' }
        @{ Id = 'original-missing-b-final'; File = 'cases/original-missing-b-final.ps1' }
        @{ Id = 'original-displaced-103-block'; File = 'cases/original-displaced-103-block.ps1' }
        @{ Id = 'original-shifted-b-baseline-line'; File = 'cases/original-shifted-b-baseline-line.ps1' }
        @{ Id = 'original-shifted-b-cue-line'; File = 'cases/original-shifted-b-cue-line.ps1' }
        @{ Id = 'either-recipient-publication-order'; File = 'cases/either-recipient-publication-order.ps1' }
    )
}
