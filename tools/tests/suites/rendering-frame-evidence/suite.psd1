@{
    Name = 'rendering-frame-evidence'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'camera-and-late-writer'; File = 'cases/camera-and-late-writer.ps1' }
        @{ Id = 'floor-visibility'; File = 'cases/floor-visibility.ps1' }
        @{ Id = 'body-vector-length'; File = 'cases/body-vector-length.ps1' }
        @{ Id = 'viewport-mismatch'; File = 'cases/viewport-mismatch.ps1' }
        @{ Id = 'readback-before-extraction'; File = 'cases/readback-before-extraction.ps1' }
        @{ Id = 'crossed-cue'; File = 'cases/crossed-cue.ps1' }
        @{ Id = 'wrong-pf1-frame'; File = 'cases/wrong-pf1-frame.ps1' }
        @{ Id = 'dropped-pf1-frame'; File = 'cases/dropped-pf1-frame.ps1' }
        @{ Id = 'missing-render-completion'; File = 'cases/missing-render-completion.ps1' }
        @{ Id = 'duplicate-render-completion'; File = 'cases/duplicate-render-completion.ps1' }
        @{ Id = 'request-before-release'; File = 'cases/request-before-release.ps1' }
        @{ Id = 'first-successor-ineligible'; File = 'cases/first-successor-ineligible.ps1' }
        @{ Id = 'blank-without-state'; File = 'cases/blank-without-state.ps1' }
        @{ Id = 'contact-world-cue'; File = 'cases/contact-world-cue.ps1' }
        @{ Id = 'contact-hud-cue'; File = 'cases/contact-hud-cue.ps1' }
        @{ Id = 'wrong-process-png'; File = 'cases/wrong-process-png.ps1' }
        @{ Id = 'camera-zero-quaternion'; File = 'cases/camera-zero-quaternion.ps1' }
        @{ Id = 'nonnumeric-body'; File = 'cases/nonnumeric-body.ps1' }
        @{ Id = 'request-before-extraction'; File = 'cases/request-before-extraction.ps1' }
        @{ Id = 'request-after-extraction'; File = 'cases/request-after-extraction.ps1' }
        @{ Id = 'wrong-request-kind'; File = 'cases/wrong-request-kind.ps1' }
        @{ Id = 'repeated-extraction'; File = 'cases/repeated-extraction.ps1' }
    )
}
