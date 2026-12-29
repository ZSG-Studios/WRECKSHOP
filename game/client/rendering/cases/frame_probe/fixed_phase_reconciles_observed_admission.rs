#[test]
fn fixed_phase_reconciles_observed_admission() {
    let zero = FixedPhase {
        before_ns: 20,
        overstep_ns: 4,
        delta_ns: 5,
        real_delta_ns: 5,
        max_delta_ns: 100,
        timestep_ns: 10,
        effective_speed: 1.0,
        first_visit_ns: None,
        after: Some((22, 9, 10)),
    };
    assert!(zero.reconciles(0, 23));
    assert!(!zero.reconciles(1, 23));
    let one = FixedPhase {
        overstep_ns: 9,
        delta_ns: 1,
        real_delta_ns: 1,
        first_visit_ns: Some(21),
        after: Some((22, 0, 10)),
        ..zero
    };
    assert!(one.reconciles(1, 23));
    let batch = Batch {
        stream: "app",
        start: 204,
        rows: vec![
            Row {
                clock: None,
                bevy: 204,
                pf1: 301,
                marks: [Some(18), Some(23), None, None, None, None, None],
                preparation: [None; 3],
                fixed: Some(one),
                fixed_visits: Some(1),
                confirmations: None,
            },
            Row {
                clock: None,
                bevy: 205,
                pf1: 302,
                marks: [Some(24), Some(30), None, None, None, None, None],
                preparation: [None; 3],
                fixed: None,
                fixed_visits: Some(0),
                confirmations: None,
            },
        ],
    };
    let mut bytes = Vec::new();
    write_fixed(&mut bytes, &batch).unwrap();
    let text = String::from_utf8(bytes).unwrap();
    let mut lines = text.lines().skip(2);
    assert_eq!(
        lines.next(),
        Some("204\t301\t23\t1\t20\t9\t1\t1\t100\t10\t1\t21\t22\t0")
    );
    assert_eq!(lines.next(), Some("205\t302\t30\t0\t\t\t\t\t\t\t\t\t\t"));
    assert!(!one.reconciles(0, 23));
    assert!(!one.reconciles(1, 21));
    assert!(
        !FixedPhase {
            after: Some((22, 1, 10)),
            ..one
        }
        .reconciles(1, 23)
    );
    assert!(
        !FixedPhase {
            after: Some((22, 0, 11)),
            ..one
        }
        .reconciles(1, 23)
    );
    assert!(!FixedPhase { after: None, ..one }.reconciles(1, 23));
}
