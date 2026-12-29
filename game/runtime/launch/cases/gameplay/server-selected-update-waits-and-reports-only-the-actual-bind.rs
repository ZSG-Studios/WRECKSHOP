#[test]
fn selected_update_waits_and_reports_only_the_actual_bind() {
    use std::cell::RefCell;

    let plan = proposal(Mode::Zero);
    let reported = RefCell::new(Vec::new());
    let attempts = std::cell::Cell::new(0);
    let mut update = host_selection_update(
        || {
            attempts.set(attempts.get() + 1);
            if attempts.get() == 1 {
                return Ok(None);
            }
            Ok(Some(ReviewedSelection {
                proposal: plan,
                retained_source: plan.source,
                minimum_anchor_lead: 300,
            }))
        },
        |result| reported.borrow_mut().push(result),
    );
    let mut world = World::new();
    update(&mut world);
    assert!(reported.borrow().is_empty());
    update(&mut world);
    assert_eq!(
        reported.borrow().as_slice(),
        &[Err(
            "Host was not started with an explicit gameplay selection"
        )]
    );
    update(&mut world);
    assert_eq!(attempts.get(), 2);
}
