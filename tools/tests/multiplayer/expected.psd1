@{
    SchemaVersion = 1
    Scope = 'windows-live'
    TickRateHz = 60
    ProcessByRecipient = @{ 'A:1' = 'A'; 'B:1' = 'B'; 'B:2' = 'BClean'; 'B:3' = 'BCrash' }

    # Ordered checkpoints. All other prerequisites are reviewed from their own receipts.
    # Motion describes the authoritative delta from the previous checkpoint.
    # Recipients are "role:epoch"; a baseline never plays historical cues.
    Samples = @(
        @{ Id = 'a-baseline'; To = @('A:1'); Baseline = @('A'); Motion = 'anchor'; Owner = 'none'; Begins = 0 }
        @{ Id = 'a-entry'; To = @('A:1'); Motion = 'right'; Owner = 'A'; Begins = 1 }
        @{ Id = 'a-held-inside'; To = @('A:1'); Motion = 'still'; Owner = 'A'; Begins = 0 }
        @{ Id = 'a-exit'; To = @('A:1'); Motion = 'right'; Owner = 'A'; Begins = 0 }
        @{ Id = 'b-first-join'; To = @('A:1','B:1'); Baseline = @('B'); Motion = 'still'; Owner = 'A'; Begins = 0 }
        @{ Id = 'b-entry'; To = @('A:1','B:1'); Motion = 'move'; Owner = 'B'; Begins = 1 }
        @{ Id = 'b-exit'; To = @('A:1','B:1'); Motion = 'move'; Owner = 'B'; Begins = 0 }
        @{ Id = 'contention-a'; To = @('A:1','B:1'); Motion = 'move'; Owner = 'A'; Begins = 0 }
        @{ Id = 'contention-b'; To = @('A:1','B:1'); Motion = 'move'; Owner = 'B'; Begins = 0 }
        @{ Id = 'repeated-input'; To = @('A:1','B:1'); Motion = 'still'; Owner = 'B'; Begins = 0 }
        @{ Id = 'addon-disabled'; To = @('A:1','B:1'); Motion = 'still'; Owner = 'B'; Begins = 0 }
        @{ Id = 'movement-denied'; To = @('A:1','B:1'); Motion = 'still'; Owner = 'B'; Begins = 0 }
        @{ Id = 'position-hidden'; To = @('A:1','B:1'); HidePosition = @('B'); Motion = 'move'; Owner = 'B'; Begins = 0 }
        @{ Id = 'contact-hidden'; To = @('A:1','B:1'); HideContact = @('B'); Motion = 'move'; Owner = 'B'; Begins = 1 }
        @{ Id = 'grants-restored'; To = @('A:1','B:1'); Motion = 'move'; Owner = 'B'; Begins = 0 }
        @{ Id = 'expired-generation'; To = @('A:1','B:1'); Motion = 'still'; Owner = 'B'; Begins = 0 }
        @{ Id = 'bad-second-command'; To = @('A:1','B:1'); Motion = 'still'; Owner = 'B'; Begins = 0 }
        @{ Id = 'bad-worker-reply'; To = @('A:1','B:1'); Motion = 'still'; Owner = 'B'; Begins = 0 }
        @{ Id = 'worker-interrupted'; To = @('A:1','B:1'); Motion = 'still'; Owner = 'B'; Begins = 0 }
        @{ Id = 'fresh-worker-control'; To = @('A:1','B:1'); Motion = 'move'; Owner = 'B'; Begins = 0 }
        @{ Id = 'b-clean-away'; To = @('A:1'); Motion = 'move'; Owner = 'A'; Begins = 0 }
        @{ Id = 'b-clean-rejoin'; To = @('A:1','B:2'); Baseline = @('B'); Motion = 'still'; Owner = 'A'; Begins = 0 }
        @{ Id = 'b-holds-before-crash'; To = @('A:1','B:2'); Motion = 'move'; Owner = 'B'; Begins = 0 }
        @{ Id = 'b-crash-away'; To = @('A:1'); Motion = 'move'; Owner = 'A'; Begins = 0 }
        @{ Id = 'b-crash-rejoin'; To = @('A:1','B:3'); Baseline = @('B'); Motion = 'still'; Owner = 'A'; Begins = 0 }
    )

    Prerequisites = @(
        '0A', '0B-REF-rust-v2', 'CORE-00', 'role-builds', 'server-graph-client-negative',
        'headless-no-display-audio', 'protocol-match-and-mismatch', 'worker-lifecycle',
        'reviewed-grants-and-host-validator', 'launcher', 'recorder-controls', 'declared-load-and-limits'
    )
    SeparateEvidence = @(
        'blank-menu-camera-and-movement-same-binaries', 'windows-two-real-graphical-clients',
        'live-server-rust-worker-request-effect-chain', 'rapier-one-step-per-active-space-tick',
        'sensor-entry-exit-hold-and-disabled-pair', 'contention-loser-and-single-commit',
        'replay-and-refusal-no-partial-effect', 'unrelated-progress-and-fresh-worker',
        'clean-leave-and-crash-rejoin-within-timeout', 'server-normal-crowded-verdicts'
    )
    FollowUp = @(
        'linux-cpu', 'linux-worker', 'linux-headless-server', 'linux-protocol',
        'windows-clients-linux-host-when-available', 'linux-graphics-pending',
        'client-guest-execution-separate', 'full-r4-impairment-and-supported-load'
    )
}
