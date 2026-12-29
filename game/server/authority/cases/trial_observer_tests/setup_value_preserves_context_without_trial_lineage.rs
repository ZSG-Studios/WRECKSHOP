#[test]
fn setup_value_preserves_context_without_trial_lineage() {
    let value = InputIntent {
        action: Action::Take,
        sequence: 1,
        ..intent()
    };
    let context = OrdinaryContext {
        peer: Entity::PLACEHOLDER,
        reliable: true,
    };
    let actual = expect_setup(from_application(GameplayInput::Setup(value), context));
    assert_eq!(actual.peer, context.peer);
    assert_eq!(actual.reliable, context.reliable);
    assert_eq!(actual.input, value);
}
