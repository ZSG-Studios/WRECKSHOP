#[test]
fn confirmation_ledger_distinguishes_zero_applied_and_missing() {
    // Timestamp requests use the same lazy helpers as the ordinary reader.
    let reads = std::cell::Cell::new(0_u64);
    let stamp = || {
        reads.set(reads.get() + 1);
        reads.get()
    };
    let mut phase = ConfirmationPhase {
        reader_ran: true,
        ..default()
    };
    for tick in 0..10_000 {
        phase.observe((3, tick, 9), stamp);
    }
    assert_eq!(reads.get(), 1);
    assert_eq!(phase.first_seen.unwrap().tick, 0);
    assert!(phase.first_applied.is_none());
    let admitted = phase.admit((3, 10_000, 9), None, stamp);
    phase.apply(admitted, stamp);
    let (event, at_read, after) = phase.first_applied.unwrap();
    assert_eq!(
        (event.tick, event.observed_ns, at_read, after),
        (10_000, 2, false, 3)
    );
    let subsequent = phase.admit((3, 10_001, 9), None, stamp);
    phase.apply(subsequent, stamp);
    assert_eq!(reads.get(), 3);

    reads.set(0);
    let mut phase = ConfirmationPhase {
        reader_ran: true,
        ..default()
    };
    let first = phase.observe((3, 1, 9), stamp);
    let admitted = phase.admit((3, 1, 9), first, stamp);
    phase.apply(admitted, stamp);
    assert_eq!(reads.get(), 2);
    assert!(phase.first_applied.unwrap().1);

    let seen = ConfirmationObservation {
        epoch: 3,
        tick: 42,
        body: 9,
        observed_ns: 100,
    };
    let reader = ConfirmationPhase {
        reader_ran: true,
        ..default()
    };
    let row = |bevy, confirmations| Row {
        clock: None,
        bevy,
        pf1: u64::from(bevy),
        marks: [None; 7],
        preparation: [None; 3],
        fixed: None,
        fixed_visits: None,
        confirmations,
    };
    let app = Batch {
        stream: "app",
        start: 7,
        rows: vec![
            row(7, Some((reader, 0))),
            row(
                8,
                Some((
                    ConfirmationPhase {
                        first_seen: Some(ConfirmationObservation { tick: 41, ..seen }),
                        first_applied: Some((seen, false, 120)),
                        ..reader
                    },
                    2,
                )),
            ),
            row(9, Some((reader, 1))),
            row(10, Some((ConfirmationPhase::default(), 0))),
        ],
    };
    let mut bytes = Vec::new();
    write_confirmations(&mut bytes, &app).unwrap();
    let text = String::from_utf8(bytes).unwrap();
    let rows: Vec<_> = text.lines().skip(2).take(4).collect();
    assert!(rows.iter().all(|row| row.split('\t').count() == 14));
    assert_eq!(rows[0].trim_end(), "7\t7\tobserved\t0");
    assert_eq!(
        rows[1],
        "8\t8\tobserved\t2\t3\t41\t9\t100\t3\t42\t9\t100\tadmission\t120"
    );
    assert_eq!(rows[2].trim_end(), "9\t9\tmissing");
    assert_eq!(rows[3].trim_end(), "10\t10\tmissing");
}
