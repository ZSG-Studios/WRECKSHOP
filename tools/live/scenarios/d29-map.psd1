@{
    DisplaySeparation = @{
        Subject = 'per-player-display'
        SeparateSubject = 'addon-read-denial'
        ResumeMovementBefore = 1280
        DisplayFences = @(
            @{ Step = 'HidePosition'; Prior = 'movement-denied'; Sample = 'position-hidden'; Wake = 1240; Before = 1280 }
            @{ Step = 'HideContact'; Prior = 'position-hidden'; Sample = 'contact-hidden'; Wake = 1320; Before = 1360 }
            @{ Step = 'Restore'; Prior = 'contact-hidden'; Sample = 'grants-restored'; Wake = 1400; Before = 1440 }
        )
        # Require actual input and reply observations on a distinct original run.
        DenialControls = @('position-hidden','contact-hidden','grants-restored')
    }
}
