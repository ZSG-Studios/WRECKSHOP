#[test]
fn crossed_and_nonoriginal_start_bindings_refuse() {
    let (request, mut original, placement) = fixture(Role::A);
    for changed in [Request { run: 14, ..request },
        Request { session: 14, ..request }, Request { identity: 14, ..request },
        Request { role: Role::B, ..request },
        Request { variant: Variant::OriginalSteadyRight, ..request },
        Request { attempt: 2, ..request }, Request { width: 1279, ..request },
        Request { height: 719, ..request }] {
        assert!(verify(changed, &original, &placement).is_err());
        assert!(verify(request, &original, &placement).is_ok());
    }
    original.steady = false;
    assert!(verify(request, &original, &placement).is_err());
    original.steady = true; original.before_anchor = false;
    assert!(verify(request, &original, &placement).is_err());
    original.before_anchor = true; original.original = false;
    assert!(verify(request, &original, &placement).is_err());
    original.original = true; original.mounted_pair = true;
    assert!(verify(request, &original, &placement).is_err());
    original.mounted_pair = false; original.pid = original.pid.saturating_add(1);
    assert!(verify(request, &original, &placement).is_err());
}
