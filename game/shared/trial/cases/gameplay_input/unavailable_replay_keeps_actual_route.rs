#[test]
fn unavailable_replay_keeps_actual_route() {
    let mut source = super::TrialSource::<0>::new();
    let seen = observe_unavailable_replay(&mut source);
    assert_eq!(
        seen,
        [
            (Some(AppendKind::Original), 2),
            (Some(AppendKind::Retry), 2),
            (Some(AppendKind::Original), 3)
        ]
    );
    assert_eq!(source.losses().unavailable_pairs, 3);
    assert!(!source.locally_accounted());
}
