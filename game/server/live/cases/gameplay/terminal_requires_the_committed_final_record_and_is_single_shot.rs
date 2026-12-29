#[test]
fn terminal_requires_the_committed_final_record_and_is_single_shot() {
    let mut game = selected(Leg::Zero);
    assert!(game.terminal(T + 56, false, true).is_none());
    assert!(matches!(
        game.terminal(T + 57, false, true),
        Some(Observation::GameplayTrialEnd {
            result: TrialEndResult::Unfinished,
            ..
        })
    ));
    assert!(game.terminal(T + 57, false, true).is_none());
    assert!(game.terminal(T + 58, true, false).is_none());

    let mut early = selected(Leg::Impaired);
    assert!(matches!(
        early.terminal(T + 56, true, false),
        Some(Observation::GameplayTrialEnd {
            result: TrialEndResult::Unfinished,
            ..
        })
    ));
    let mut missing = selected(Leg::Impaired);
    assert!(matches!(
        missing.terminal(T + 57, false, false),
        Some(Observation::GameplayTrialEnd {
            result: TrialEndResult::Lost,
            ..
        })
    ));
}
