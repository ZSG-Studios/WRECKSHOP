#[test]
fn impaired_timeline_keeps_the_drop_inversion_and_ordered_tie() {
    let ticks = timeline(Leg::Impaired);
    assert!(
        ticks
            .iter()
            .map(|tick| tick.offset)
            .eq([0, 1, 2, 3, 4, 5, 6, 7, 8, 13])
    );
    let decisions = ticks.iter().filter_map(|tick| {
        tick.source
            .map(|source| (tick.offset, source.event, source.disposition))
    });
    assert!(decisions.eq([
        (0, E0, Retain),
        (1, E1, Retain),
        (2, E2, Drop),
        (3, E3, Retain),
        (4, E4, Retain)
    ]));
    let releases = ticks.iter().flat_map(|tick| {
        tick.releases
            .iter()
            .map(move |row| (tick.offset, row.ordinal, row.event, row.kind))
    });
    assert!(releases.eq([
        (5, 0, E1, Original),
        (5, 1, E3, Original),
        (6, 2, E1, CopyKind::Copy),
        (7, 3, E0, Original),
        (8, 4, E0, CopyKind::Copy),
        (13, 5, E4, Original),
    ]));
}
