#[test]
fn missed_original_cannot_be_relabelled_as_copy() {
    let mut trial = Fixture::<_, 1>::new(Leg::Impaired, T).unwrap();
    assert!(matches!(
        trial.at_source(T + 1, E1, source(E1, true), |_, _, _, _| {}),
        SourceResult::Retained
    ));
    trial.release_due(
        T + 6,
        |_| panic!("unexpected copy"),
        |_, _| panic!("relabeled original"),
    );
    let mut cancelled = 0;
    assert!(
        trial
            .finish(T + FINAL_OFFSET, |item, tick, kind| {
                assert_eq!(item.value, (E1, 160));
                assert_eq!(tick, T + 1);
                assert_eq!(kind, CopyKind::Original);
                cancelled += 1;
            })
            .is_err()
    );
    assert_eq!(cancelled, 1);
}
