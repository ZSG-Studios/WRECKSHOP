#[test]
fn zero_timeline_retains_and_releases_each_original_at_its_source_slot() {
    let ticks = timeline(Leg::Zero);
    assert_eq!(ticks.len(), 5);
    for (index, event) in [E0, E1, E2, E3, E4].into_iter().enumerate() {
        assert_eq!(ticks[index].offset, index as u8);
        assert_eq!(
            ticks[index].source,
            Some(SourceDecision {
                event,
                disposition: Retain,
            })
        );
        assert_eq!(
            ticks[index].releases,
            &[Release {
                ordinal: index as u8,
                event,
                kind: Original,
            }]
        );
    }
}
