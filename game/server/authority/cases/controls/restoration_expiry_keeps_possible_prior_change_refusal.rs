#[test]
fn restoration_expiry_keeps_possible_prior_change_refusal() {
    let mut slot = Restoration::new().unwrap();
    let owner = binding();
    let current = FakeValue::new();
    let value = FakeValue::new();
    let release = gated(&mut slot, owner, value);
    let reason = slot.poll(owner, owner.before_tick).err().unwrap();
    assert_eq!(
        reason.reason(),
        "control deadline expired; prior changes may have applied"
    );
    release.send(()).unwrap();
    closed(&mut slot, &current);
    // Policy/grants live outside this state machine. No rollback API exists here.
}
