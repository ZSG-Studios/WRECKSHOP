/// Control: a clean refusal keeps the guest and its state.
#[test]
fn e3_control_a_clean_refusal_keeps_the_guest() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let guest = accept(open(&runtime, &module), 3, 1);
    let (guest, outcome) = guest.exchange(&request(3, 3), 48).unwrap();
    assert_eq!(outcome, Outcome::Declined);
    assert_eq!(runtime.live_guests(), 1);
    let guest = accept(guest, 3, 3);
    assert_eq!(runtime.live_guests(), 1);
    drop(guest);
    assert_eq!(runtime.live_guests(), 0);
}
