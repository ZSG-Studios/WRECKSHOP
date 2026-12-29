# Independent LIVE-01 inventory. Freeze this file and the referenced inputs before discovery.
# Review each ID once against its own evidence. Missing, stale or skipped evidence stays open.
@{
    SchemaVersion = 1
    Check = 'LIVE-01'
    Subject = 'experiences/movement/multiplayer'
    TickRateHz = 60
    Inputs = @{
        Checkpoints = 'tools/tests/multiplayer/expected.psd1'
        Comparator = 'tools/tests/multiplayer/compare.ps1'
        Scenario = 'tools/live/scenarios/first-playable.psd1'
        Schedule = 'tools/tests/multiplayer/impairment.ps1'
        ScheduleCases = 'tools/tests/multiplayer/impairment-cases.ps1'
        RejoinVariants = 'tools/live/scenarios/rejoin-variants.psd1'
        RejoinAdapter = 'tools/live/scenarios/rejoin.ps1'
        RejoinCases = 'tools/tests/multiplayer/rejoin-cases.ps1'
    }
    Record = @(
        'Freeze the source, settings, expected files and artifact identities before discovery. Associate the same UTC run with host, worker, client-a and client-b logs, result.json and tick comparison.'
        'Record each case ID, scope, command and exit, participant and generation, actual observation, exact control reason, trace location, losses, first difference, owner, reviewer and outstanding work.'
    )
    # Handoff IDs include expected.psd1 prerequisites. A prerequisite run is separate
    # from the measured pair even when it also needs a host or a graphical client.
    Handoffs = @(
        @{
            Id = '0A'
            Evidence = 'Standalone world graph and loaded modules, hierarchy, slot reuse, snapshot into a fresh epoch, canonical state and events across perturbed task orders, clean exit.'
            Refusal = 'Cycle changes neither object. Reused and restored old handles fail.'
        }
        @{
            Id = '0B-REF-rust-v2'
            Evidence = 'Independent Rust worker bytes for both 48-byte records, all eight masks, bounds, unchanged refusal region and subsequent valid exchange.'
            Refusal = 'Invalid input refused without changing the 64-byte region. Guest-only success cannot prove host rejection.'
        }
        @{
            Id = 'CORE-00'
            Evidence = 'Windowless blank session starts and exits without Sandbox, guest or callback. Preserve offline catalog.'
            Refusal = 'Unknown experience and missing addon each name the missing input and start nothing.'
        }
        @{
            Id = 'role-builds'
            Evidence = 'Separate Windows client and server builds with distinct outputs. Pin source and local changes, target, features, binaries, worker, Rust guest, experience lock and both profiles.'
            Refusal = 'Combined feature graph or mismatched artifacts cannot qualify either role.'
        }
        @{
            Id = 'server-graph-client-negative'
            Evidence = 'Resolve server alone against the audit forbidden list. Identify parents for allowed type-only crates.'
            Refusal = 'Apply the same rule to the client graph and retain the named forbidden dependencies.'
        }
        @{
            Id = 'headless-no-display-audio'
            Evidence = 'Stage 1 requires actual Windows dedicated startup, a working isolated worker, gameplay and clean shutdown without window, graphics or audio initialization on the server. Verify device-free operation separately at Windows release qualification.'
            Refusal = 'A graph pass or a hidden graphical session alone leaves startup open. Device availability during Stage 1 cannot establish a device-free pass.'
        }
        @{
            Id = 'protocol-match-and-mismatch'
            Evidence = 'Match message, component and channel registration, protocol version, package and rate across roles. Compatible fresh B joins after the control.'
            Refusal = 'Mismatched B receives a specific refusal before joining. Host and A keep advancing. A client error after admission or timeout is insufficient.'
        }
        @{
            Id = 'worker-lifecycle'
            Evidence = 'Reviewed exchange vectors and supervised worker start, module identity, exchange deadline, failure, bounded restart and clean stop. Preserve standalone worker checks.'
            Refusal = 'Silent or failed worker cannot stall the host beyond budget or cause native execution.'
        }
        @{
            Id = 'reviewed-grants-and-host-validator'
            Evidence = 'Daybreak review and matched controls for development connection, policy, input and correlated reply validation. Include corrected hidden-field vector accepted once.'
            Refusal = 'Missing or misspelled grant, removed grant between Prepare and Decide, hidden-field reply, stale generation and replay each retain their distinct expected decisions and unchanged protected state.'
        }
        @{
            Id = 'launcher'
            Evidence = 'Xmake host and join, explicit experience and policy, offline catalog on both roles, run identity, observed signals, control acknowledgments and independent observer ready.'
            Refusal = 'Unknown or incomplete arguments fail with usage. Missing inputs cannot start a default game.'
        }
        @{
            Id = 'recorder-controls'
            Evidence = 'Known stall visible at matching tick and frame. Scheduled ticks reconcile with completed work plus debt from monotonic time.'
            Refusal = 'Stalled writer records lost ranges without changing simulation. Invalidate affected windows and leave unavailable metrics unavailable.'
        }
        @{
            Id = 'declared-load-and-limits'
            Evidence = 'Before measuring, freeze server load and limits, proposed minimum client hardware, settings, pacing, response and stall limits, windows and recorder configuration.'
            Refusal = 'Post-run thresholds or missing limits cannot establish qualification.'
        }
        @{
            Id = 'seeded-proxy-handoff'
            Evidence = 'Testing owns seeded proxy readiness per delivery.md. Daybreak owns review and permitted closed-loop test-only UDP integration. Record actual readiness in Stage 1 separately from both gameplay schedules. Full R4 execution remains later.'
            Refusal = 'Neither the offline model nor an in-app fixture establishes proxy availability.'
        }
        @{
            Id = 'seeded-gameplay-fixture'
            Evidence = 'QA4 supplies the offline synthetic schedule and independent tick-driven test consumer. Keep the 16 offline cases separate from live gameplay observations and delivery.md proxy readiness.'
            Refusal = 'An offline schedule alone leaves integration open. No gameplay trace supplies UDP proxy evidence.'
        }
    )

    # Runtime groups reference the existing QA observations. They do not create
    # another sample list or derive expected values from actual host output.
    Runtime = @(
        @{
            Id = 'blank-menu-camera-and-movement-same-binaries'
            Evidence = 'Verify blank menu and camera first, then movement on identical role artifacts with movement-rust@0.1.0 selected in both profiles. Check menu and camera before B and during play.'
            Refusal = 'A substituted experience, different build or offline catalog does not qualify.'
        }
        @{
            Id = 'windows-two-real-graphical-clients'
            Evidence = 'One Windows headless authority and one supervised server worker. Observe two distinct graphical client processes on hardware with floor, camera, body, ownership and connection state. Keep manual control evidence separate from scripts.'
            Refusal = 'No history on first B. Do not launch B until A has committed motion, entered, held, exited and stopped.'
        }
        @{
            Id = 'live-server-rust-worker-request-effect-chain'
            Evidence = 'Link real player input, epoch, sequence, target and collected ticks, host request, worker generation and v2 reply, single bounded committed step and both confirmed views. Exercise both signs and lane limits.'
            Refusal = 'No accepted guest result means no input-driven displacement. Neither native stepping alone nor standalone worker output proves the chain.'
        }
        @{
            Id = 'rapier-one-step-per-active-space-tick'
            Evidence = 'Trace receive, Collect, Prepare, exchange, Decide, 3D step, Finish, Publish and send. Count one solve per active authoritative space per committed tick at 60 Hz through stall, catch-up, pause and two presentation-only frames.'
            Refusal = 'Extra solve, skipped debt or presentation-only motion fails. Keep preview and prediction counters separate.'
        }
        @{
            Id = 'sensor-entry-exit-hold-and-disabled-pair'
            Evidence = 'One begin per entry, one end per exit, no repeats during hold. Restore overlap silently. Separate headless buffer control covers 10000 crossings including catch-up and return to initial buffer size.'
            Refusal = 'Disabled kinematic-static pair produces no hit. Unregistered message cleanup control exposes retention.'
        }
        @{
            Id = 'contention-loser-and-single-commit'
            Evidence = 'A releases and B moves the same body. Compete at shared ticks in both orders with A then B winning. Keep actual loser reasons, repeated action keys and one effect per accepted movement.'
            Refusal = 'Reverse arrival cannot change winners. A still sample alone cannot prove retransmission or coalescing.'
        }
        @{
            Id = 'offline-local-same-rules'
            Evidence = 'Separate offline local session follows the same server rules for accepted, missing and refused movement.'
            Refusal = 'Catalog access or a local motion shortcut cannot substitute for observed settlement.'
        }
        @{
            Id = 'input-settlement'
            Evidence = 'Compare admitted and settled keys to independent expected order. Include early, on-time, late, both window edges, queue bound, higher sequence for equal target, retransmitted loss, lost run, reversed arrival and disconnect with queued input.'
            Refusal = 'Missing held input is neutral. Late held input is refused. A valid late one-shot moves once to next Collect with both ticks recorded. Refuse changed duplicates, expired and excess entries.'
        }
        @{
            Id = 'grants-and-visibility'
            Evidence = 'Test addon disablement, movement denial, addon read denial and restoration separately from per-player visibility. Observe policy revision, guest fields and each recipient independently.'
            Refusal = 'No disabled instance or denied movement. B sees zero for the hidden field and no hidden contact cue. A sees the true position and one acknowledged cue. Denied addon reads cannot produce a cue from hidden contact. Restoration resumes permitted movement.'
        }
        @{
            Id = 'replay-and-refusal-no-partial-effect'
            Evidence = 'Daybreak-reviewed observations for replaced nonzero generation including restart and rejoin, invalid second host intent, malformed, late, duplicate and wrong-correlation replies. Both-valid host group commits once.'
            Refusal = 'No partial pose, counters, contact, event, receipt or replicated effect. Preserve exact reason and successful corrected control.'
        }
        @{
            Id = 'unrelated-progress-and-fresh-worker'
            Evidence = 'Interrupt only the worker mid-request. Observe continuing host and client work, new incarnation from committed state, fresh success, bounded retries and visible disable. Record cold start, first reply, recovery, peak memory and pending work.'
            Refusal = 'No old response, cue, sound or uncommitted effect after interruption.'
        }
        @{
            Id = 'clean-leave-and-crash-rejoin-within-timeout'
            Evidence = 'RP3 main capture observes B:1 clean leave and A movement before B:2 baseline. B:2 then crashes while holding control. Require actual host retirement by the configured 10-second expiry before the scheduled A take, then A movement before B:3 starts. RP3 crash-rejoin-inside-timeout is a separate fresh-host variant with RP4 lifecycle and observation checks. Match stable player, new generation and fresh baseline on each return.'
            Refusal = 'No stale control, queued effect or historical cue. A process exit, planned delay or deadline cannot prove host retirement or admission before expiry. RP4 offline checks do not prove either live path.'
        }
        @{
            Id = 'rejoin-identity-controls'
            Evidence = 'Use the RP3 main expiry capture for return after timeout. Use the independent RP3 concurrent-same-player variant with RP4 to require the replacement attempt while the original process is still alive, host retirement before the new baseline and exactly one movement effect. Keep the different-player same-name control separately reviewed.'
            Refusal = 'Only one active controlling generation. A matching name cannot replace another player.'
        }
        @{
            Id = 'confirmed-tick-agreement'
            Evidence = 'Use compare.ps1 for all 25 ordered checkpoints and 44 recipient observations. Match host tick, body, integer millimetres, owner, revision, contacts and visible cues across first join and both returns. Retain raw traces and first divergence per participant.'
            Refusal = 'Missing, duplicate, stale, interpolated or mismatched samples cannot pass. Preserve the comparator negative controls separately.'
        }
        @{
            Id = 'gameplay-impairment-observed'
            Evidence = 'Keep the original live checkpoint run unchanged. Run ordinary and disrupted gameplay separately against the frozen QA4 schedules. Verify actual consumer deliveries, settlement, effects and cues independently in each run. Observe a real delivery inversion in the disrupted run.'
            Refusal = 'A missing run, generated observations, an incomplete effects trace or no observed inversion in the disrupted run leaves this case open.'
        }
        @{
            Id = 'server-normal-crowded-verdicts'
            Evidence = 'Separate server, normal client and crowded client reports with tick, frame, settings, input and available presentation measures. Record unavailable stretch workloads and separate physical GPU, loopback, LAN and cross-play scope.'
            Refusal = 'No missing value as zero, no cross-clock subtraction and no unsupported load claim.'
        }
    )

    Impairment = @{
        Layer = 'in-app synthetic gameplay events'
        EventIds = @('e0','e1','e2','e3','e4')
        # One original per logical tick from zero. Independently specified reference,
        # never populated by running the model or reading the observed delivery log.
        Policy = @{
            Seed = 1
            LatencyTicks = 2
            JitterTicks = 2
            ReorderDelayTicks = 5
            LossPer10000 = 6800
            DuplicatePer10000 = 5000
            ReorderPer10000 = 3000
        }
        Dropped = @('e2')
        Deliveries = @(
            @{ DeliveryTick = 5; EventId = 'e1'; SourceTick = 1; Copy = 0 }
            @{ DeliveryTick = 5; EventId = 'e3'; SourceTick = 3; Copy = 0 }
            @{ DeliveryTick = 6; EventId = 'e1'; SourceTick = 1; Copy = 1 }
            @{ DeliveryTick = 7; EventId = 'e0'; SourceTick = 0; Copy = 0 }
            @{ DeliveryTick = 8; EventId = 'e0'; SourceTick = 0; Copy = 1 }
            @{ DeliveryTick = 13; EventId = 'e4'; SourceTick = 4; Copy = 0 }
        )
        Evidence = @(
            'Freeze the event-to-action mapping, original action keys, target ticks and expected effects before collection. Keep a zero-impairment control delivering each original once at its source tick.'
            'Record actual enqueue, loss, delay, copy and dequeue decisions by source ordinal, logical tick and copy index. Preserve source order on ties. Observe the consumer independently of the scheduler.'
            'Follow delivered actions through ordinary settlement, confirmed effects and cues. A duplicate retains its key. A dropped fixture event has no delivery. Distinguish subsequent legitimate retries from the original event.'
            'Retain seed, settings, input identity, actual inversion, first difference and run scope. Keep the unmodified multiplayer run separate.'
        )
        Limit = 'Verify seeded simulator availability separately in Stage 1. Neither offline fixtures nor gameplay observations establish simulator readiness or transport behavior. Full transport qualification remains at R4.'
    }

    FollowUp = @{
        # D-25 defers Linux setup and execution to platform qualification; these do not gate Stage 1 or entry into Stage 2. Keep all launch obligations and verdicts separate.
        PlatformQualificationDeferred = @('linux-pinned-tools','linux-cpu','linux-worker','linux-headless-server','linux-protocol','windows-clients-linux-host-when-available')
        SeparateUntilObserved = @('client-guest-execution-separate','two-machine-lan','linux-graphics-pending')
        Later = @(
            'full-r4-impairment-and-supported-load'
            'both-dimensions-prediction-correction-replay-resync'
            'construction-third-late-observer'
            'n2-unrelated-active-package-and-full-language-matrix'
            'store-durable-receipt-recovery'
            'installed-role-repeat'
            'desktop-launch-pairs-and-mixed-clients'
            'apple-silicon-follow-up'
            'stretch-scale-workloads'
        )
    }
}
