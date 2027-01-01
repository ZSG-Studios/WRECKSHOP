#[test]
fn paired_selection_binds_mode_role_and_layout() {
    let pending = SelectionKind::parse("A", true).unwrap();
    assert_eq!(pending, SelectionKind::PendingA);
    assert_eq!(pending.role(), "A");

    let a = SelectionKind::parse("EarlyMovement:A", true).unwrap();
    let b = SelectionKind::parse("EarlyMovement:B", false).unwrap();
    assert_eq!(a, SelectionKind::EarlyMovementA);
    assert_eq!(b, SelectionKind::EarlyMovementB);
    assert_eq!(a.role(), "A");
    assert_eq!(b.role(), "B");
    #[cfg(all(windows, debug_assertions))]
    {
        use crate::client::rendering::SteadyRole;

        assert!(pending.layout_role().is_none());
        assert!(matches!(a.layout_role(), Some(SteadyRole::A)));
        assert!(matches!(b.layout_role(), Some(SteadyRole::B)));
    }

    assert!(SelectionKind::parse("EarlyMovement:A", false).is_none());
    assert!(SelectionKind::parse("EarlyMovement:B", true).is_none());
    for wrong in ["", "B", "EarlyMovement:B:2", "Steady:A", "earlymovement:A"] {
        assert!(SelectionKind::parse(wrong, true).is_none());
        assert!(SelectionKind::parse(wrong, false).is_none());
    }
    assert!(SelectionKind::parse("A", false).is_none());
}
