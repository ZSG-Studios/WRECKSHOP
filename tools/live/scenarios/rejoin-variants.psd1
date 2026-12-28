@{
    SchemaVersion = 1
    Scope = 'windows-live-rejoin-variants'
    Experience = 'movement'
    TickRateHz = 60
    InputLeadTicks = 6
    TimeoutSeconds = 10

    # Each variant has a fresh host and a future anchor chosen from its observed tick.
    # BOriginal and BReplacement are fixture roles for the same logical player.
    Variants = @{
        'crash-rejoin-inside-timeout' = @{
            Scripts = @{
                BOriginal = @(
                    @{ Tick = 30; Action = 'take' }
                    @{ Tick = 60; Action = 'right'; Count = 20 }
                )
                BReplacement = @(
                    @{ Tick = 220; Action = 'take' }
                    @{ Tick = 240; Action = 'right' }
                )
            }
            Steps = @(
                @{ Action = 'Start'; Role = 'Host' }
                @{ Action = 'Wait'; Role = 'Host'; Signal = 'host-ready' }
                @{ Action = 'Start'; Role = 'BOriginal'; Player = 'B'; Attempt = 1 }
                @{ Action = 'Wait'; Role = 'BOriginal'; Signal = 'original-holds-after-entry'; Tick = 94 }
                @{ Action = 'Stop'; Role = 'BOriginal'; Mode = 'Crash'; Before = 150 }
                @{ Action = 'Start'; Role = 'BReplacement'; Player = 'B'; Attempt = 2; After = 'observed-crash-exit' }
                @{ Action = 'Wait'; Role = 'Host'; Signal = 'replacement-retired-old-peer-before-timeout'; By = 210 }
                @{ Action = 'Wait'; Role = 'BReplacement'; Signal = 'replacement-first-baseline'; By = 210 }
                @{ Action = 'Wait'; Role = 'BReplacement'; Signal = 'replacement-moves-once'; Tick = 254 }
                @{ Action = 'Stop'; Role = 'BReplacement'; Mode = 'Clean' }
                @{ Action = 'Stop'; Role = 'Host'; Mode = 'Clean' }
            )
            ExpectedOrder = @('original-holds-after-entry','observed-crash-exit','replacement-attempt','old-peer-retired-by-replacement','replacement-active','replacement-first-baseline','replacement-moves-once')
            Expected = @{ OriginalXmm = 100; OriginalHits = 1; BaselineXmm = 100; BaselineHits = 1; MoveXmm = 110; NewCueCount = 0 }
        }
        'concurrent-same-player' = @{
            Scripts = @{
                BOriginal = @(
                    @{ Tick = 30; Action = 'take' }
                    @{ Tick = 60; Action = 'right'; Count = 20 }
                    @{ Tick = 240; Action = 'left' }
                )
                BReplacement = @(
                    @{ Tick = 220; Action = 'take' }
                    @{ Tick = 240; Action = 'right' }
                )
            }
            Steps = @(
                @{ Action = 'Start'; Role = 'Host' }
                @{ Action = 'Wait'; Role = 'Host'; Signal = 'host-ready' }
                @{ Action = 'Start'; Role = 'BOriginal'; Player = 'B'; Attempt = 1 }
                @{ Action = 'Wait'; Role = 'BOriginal'; Signal = 'original-holds-after-entry'; Tick = 94 }
                @{ Action = 'Start'; Role = 'BReplacement'; Player = 'B'; Attempt = 2; After = 'observed-original-still-live' }
                @{ Action = 'Wait'; Role = 'Host'; Signal = 'overlap-retired-old-generation'; By = 210 }
                @{ Action = 'Wait'; Role = 'BReplacement'; Signal = 'replacement-first-baseline'; By = 210 }
                @{ Action = 'Wait'; Role = 'Host'; Signal = 'single-generation-effect'; Tick = 254 }
                @{ Action = 'Stop'; Role = 'BOriginal'; Mode = 'CleanIfRunning' }
                @{ Action = 'Stop'; Role = 'BReplacement'; Mode = 'Clean' }
                @{ Action = 'Stop'; Role = 'Host'; Mode = 'Clean' }
            )
            ExpectedOrder = @('original-holds-after-entry','observed-original-still-live','replacement-attempt','old-peer-retired-by-replacement','replacement-active','replacement-first-baseline','single-generation-effect')
            Expected = @{ OriginalXmm = 100; OriginalHits = 1; BaselineXmm = 100; BaselineHits = 1; MoveXmm = 110; NewCueCount = 0 }
        }
    }
}
