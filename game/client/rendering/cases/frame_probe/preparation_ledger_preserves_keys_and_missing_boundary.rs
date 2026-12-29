#[test]
fn preparation_ledger_preserves_keys_and_missing_boundary() {
    let batch = Batch {
        stream: "render",
        start: 204,
        rows: vec![Row {
            clock: None,
            bevy: 204,
            pf1: 301,
            marks: [None; 7],
            preparation: [Some(21), None, Some(35)],
            fixed: None,
            fixed_visits: None,
            confirmations: None,
        }],
    };
    let mut bytes = Vec::new();
    write_prepare(&mut bytes, &batch).unwrap();
    assert_eq!(
        String::from_utf8(bytes).unwrap(),
        concat!(
            "# frame-prepare-v1\twindow=384\tanchor=204\n",
            "bevy_frame\tpf1_frame\tafter_prepare_views_ns\tafter_queue_ns\tafter_phase_sort_ns\n",
            "204\t301\t21\t\t35\n",
            "# end\trender\trecorded=1\tanchor=204\n",
        )
    );
}
