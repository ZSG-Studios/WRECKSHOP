@{
    SchemaVersion = 1
    TickRateHz = 60
    InputLeadTicks = 6
    MinimumAnchorLeadTicks = 300
    Scripts = @{
        'A:1' = @(
            @{ Tick = 30; Action = 'take' }
            @{ Tick = 60; Action = 'right'; Count = 4 }
            @{ Tick = 80; Action = 'left'; Count = 3 }
            @{ Tick = 100; Action = 'right'; Count = 4 }
        )
    }
    # Inclusive ranges. Edges are sampled from the start pose and observed at commit.
    Physical = @(
        @{ From = 59; To = 59; Xmm = -100; Hits = 0; Inside = $false; Edge = 'none' }
        @{ From = 60; To = 60; Xmm = -90; Hits = 0; Inside = $false; Edge = 'none' }
        @{ From = 61; To = 61; Xmm = -80; Hits = 0; Inside = $false; Edge = 'none' }
        @{ From = 62; To = 62; Xmm = -70; Hits = 0; Inside = $false; Edge = 'none' }
        @{ From = 63; To = 63; Xmm = -60; Hits = 1; Inside = $true; Edge = 'begin' }
        @{ From = 64; To = 79; Xmm = -60; Hits = 1; Inside = $true; Edge = 'none' }
        @{ From = 80; To = 80; Xmm = -70; Hits = 1; Inside = $true; Edge = 'none' }
        @{ From = 81; To = 81; Xmm = -80; Hits = 1; Inside = $true; Edge = 'none' }
        @{ From = 82; To = 82; Xmm = -90; Hits = 1; Inside = $false; Edge = 'exit' }
        @{ From = 83; To = 99; Xmm = -90; Hits = 1; Inside = $false; Edge = 'none' }
        @{ From = 100; To = 100; Xmm = -80; Hits = 1; Inside = $false; Edge = 'none' }
        @{ From = 101; To = 101; Xmm = -70; Hits = 1; Inside = $false; Edge = 'none' }
        @{ From = 102; To = 102; Xmm = -60; Hits = 2; Inside = $true; Edge = 'begin' }
        @{ From = 103; To = 110; Xmm = -50; Hits = 2; Inside = $true; Edge = 'none' }
    )
    DeniedBeginOffset = 63
    RestoredBeginOffset = 102
    RestoredCueOffset = 103
    FinalOffset = 110
}
