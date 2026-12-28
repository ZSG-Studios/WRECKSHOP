@{
    SchemaVersion = 1
    Subject = 'experiences/movement/multiplayer'
    Experience = 'movement'
    Module = 'movement-rust@0.1.0'
    TickRateHz = 60
    InputLeadTicks = 6
    MinimumAnchorLeadTicks = 300
    InitialXmm = -100
    StrideMm = 10

    # Ticks are offsets from one authority tick chosen and recorded before client A starts.
    # A single offset per target leaves the client to send one normal input per row.
    Scripts = @{
        'A:1' = @(
            @{ Tick = 30; Action = 'take' }
            @{ Tick = 60; Action = 'right'; Count = 11 }
            @{ Tick = 160; Action = 'right'; Count = 9 }
            @{ Tick = 800; Action = 'release' }
            @{ Tick = 950; Action = 'take' }
            @{ Tick = 970; Action = 'left' }
            @{ Tick = 1000; Action = 'release' }
            @{ Tick = 1020; Action = 'take' }
            @{ Tick = 2020; Action = 'take' }
            @{ Tick = 2040; Action = 'right' }
            @{ Tick = 2690; Action = 'release' }
            @{ Tick = 3440; Action = 'take' }
            @{ Tick = 3460; Action = 'right' }
        )
        'B:1' = @(
            @{ Tick = 810; Action = 'take' }
            @{ Tick = 840; Action = 'left'; Count = 11 }
            @{ Tick = 890; Action = 'left'; Count = 9 }
            @{ Tick = 930; Action = 'release' }
            @{ Tick = 950; Action = 'take' }
            @{ Tick = 1020; Action = 'take' }
            @{ Tick = 1040; Action = 'right'; Count = 2 }
            @{ Tick = 1120; Action = 'right' }
            @{ Tick = 1200; Action = 'right' }
            @{ Tick = 1280; Action = 'right' }
            @{ Tick = 1360; Action = 'right'; Count = 2 }
            @{ Tick = 1440; Action = 'right'; Count = 16 }
            @{ Tick = 1520; Action = 'right' }
            @{ Tick = 1600; Action = 'right' }
            @{ Tick = 1680; Action = 'right' }
            @{ Tick = 1760; Action = 'right' }
            @{ Tick = 1840; Action = 'right' }
        )
        'B:2' = @(
            @{ Tick = 2710; Action = 'take' }
            @{ Tick = 2730; Action = 'right' }
        )
        # Epoch 3 is an observer. Its launch omits --script and uses public Begin.
    }

    # These values are independently derived from the input counts and lane geometry.
    # Sample names and recipient schedules follow tools/tests/multiplayer/expected.psd1.
    Samples = @(
        @{ Id = 'a-baseline'; By = 20; Attempt = 'A:1'; Xmm = -100; Owner = 'none'; Hits = 0 }
        @{ Id = 'a-entry'; Tick = 84; Xmm = 10; Owner = 'A'; Hits = 1 }
        @{ Id = 'a-held-inside'; Tick = 144; Xmm = 10; Owner = 'A'; Hits = 1 }
        @{ Id = 'a-exit'; Tick = 184; Xmm = 100; Owner = 'A'; Hits = 1 }
        @{ Id = 'b-first-join'; By = 784; Attempt = 'B:1'; Xmm = 100; Owner = 'A'; Hits = 1 }
        @{ Id = 'b-entry'; Tick = 864; Xmm = -10; Owner = 'B'; Hits = 2 }
        @{ Id = 'b-exit'; Tick = 912; Xmm = -100; Owner = 'B'; Hits = 2 }
        @{ Id = 'contention-a'; Tick = 984; Xmm = -110; Owner = 'A'; Hits = 2 }
        @{ Id = 'contention-b'; Tick = 1054; Xmm = -90; Owner = 'B'; Hits = 2 }
        @{ Id = 'repeated-input'; Tick = 1080; Xmm = -90; Owner = 'B'; Hits = 2 }
        @{ Id = 'addon-disabled'; Tick = 1134; Xmm = -90; Owner = 'B'; Hits = 2 }
        @{ Id = 'movement-denied'; Tick = 1214; Xmm = -90; Owner = 'B'; Hits = 2 }
        @{ Id = 'position-hidden'; Tick = 1294; Xmm = -80; Owner = 'B'; Hits = 2 }
        @{ Id = 'contact-hidden'; Tick = 1376; Xmm = -60; Owner = 'B'; Hits = 3 }
        @{ Id = 'grants-restored'; Tick = 1469; Xmm = 100; Owner = 'B'; Hits = 3 }
        @{ Id = 'expired-generation'; Tick = 1534; Xmm = 100; Owner = 'B'; Hits = 3 }
        @{ Id = 'bad-second-command'; Tick = 1614; Xmm = 100; Owner = 'B'; Hits = 3 }
        @{ Id = 'bad-worker-reply'; Tick = 1694; Xmm = 100; Owner = 'B'; Hits = 3 }
        @{ Id = 'worker-interrupted'; Tick = 1774; Xmm = 100; Owner = 'B'; Hits = 3 }
        @{ Id = 'fresh-worker-control'; Tick = 1854; Xmm = 110; Owner = 'B'; Hits = 3 }
        @{ Id = 'b-clean-away'; Tick = 2054; Xmm = 120; Owner = 'A'; Hits = 3 }
        @{ Id = 'b-clean-rejoin'; By = 2670; Attempt = 'B:2'; Xmm = 120; Owner = 'A'; Hits = 3 }
        @{ Id = 'b-holds-before-crash'; Tick = 2744; Xmm = 130; Owner = 'B'; Hits = 3 }
        @{ Id = 'b-crash-away'; Tick = 3474; RequiresPeerExpiry = @{ Attempt = 'B:2'; TimeoutSeconds = 10; Before = 3440 }; Xmm = 140; Owner = 'A'; Hits = 3 }
        @{ Id = 'b-crash-rejoin'; By = 4074; Attempt = 'B:3'; Xmm = 140; Owner = 'A'; Hits = 3 }
    )
    BeforeB = 'a-exit'
    BlankSteps = @(
        @{ Action = 'Start'; Role = 'Blank'; Attempt = 1 }
        @{ Action = 'Wait'; Role = 'Blank'; Signal = 'blank-menu-camera' }
        @{ Action = 'Stop'; Role = 'Blank'; Attempt = 1; Mode = 'Clean' }
    )
    Steps = @(
        @{ Action = 'Start'; Role = 'Host' }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'host-ready' }
        @{ Action = 'Start'; Role = 'A'; Attempt = 1; Script = 'A:1' }
        @{ Action = 'Wait'; Role = 'A'; Signal = 'a-baseline' }
        @{ Action = 'Wait'; Role = 'A'; Signal = 'a-entry' }
        @{ Action = 'Wait'; Role = 'A'; Signal = 'a-held-inside' }
        @{ Action = 'Wait'; Role = 'A'; Signal = 'a-exit' }
        @{ Action = 'Start'; Role = 'B'; Attempt = 1; Script = 'B:1' }
        @{ Action = 'Wait'; Role = 'B'; Signal = 'b-first-join' }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'b-entry' }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'b-exit' }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'contention-a' }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'contention-b' }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'repeated-input' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'addon-disabled'; Before = 1120 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'addon-disabled' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'movement-denied'; Before = 1200 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'movement-denied' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'position-hidden'; Before = 1280 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'position-hidden' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'contact-hidden'; Before = 1360 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'contact-hidden' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'grants-restored'; Before = 1440 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'grants-restored' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'expired-generation'; Before = 1520 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'expired-generation' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'bad-second-command'; Before = 1600 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'bad-second-command' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'bad-worker-reply'; Before = 1680 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'bad-worker-reply' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'worker-interrupted'; Before = 1760 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'worker-interrupted' }
        @{ Action = 'Control'; Role = 'Host'; Control = 'fresh-worker-control'; Before = 1840 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'fresh-worker-control' }
        @{ Action = 'Stop'; Role = 'B'; Attempt = 1; Mode = 'Clean'; Before = 2020 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'b-clean-away' }
        @{ Action = 'Start'; Role = 'B'; Attempt = 2; Script = 'B:2' }
        @{ Action = 'Wait'; Role = 'B'; Signal = 'b-clean-rejoin' }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'b-holds-before-crash' }
        @{ Action = 'Stop'; Role = 'B'; Attempt = 2; Mode = 'Crash'; Before = 2780 }
        @{ Action = 'Wait'; Role = 'Host'; Signal = 'b-crash-away' }
        @{ Action = 'Start'; Role = 'B'; Attempt = 3 }
        @{ Action = 'Wait'; Role = 'B'; Signal = 'b-crash-rejoin' }
        @{ Action = 'Stop'; Role = 'B'; Attempt = 3; Mode = 'Clean' }
        @{ Action = 'Stop'; Role = 'A'; Attempt = 1; Mode = 'Clean' }
        @{ Action = 'Stop'; Role = 'Host'; Mode = 'Clean' }
    )
}
