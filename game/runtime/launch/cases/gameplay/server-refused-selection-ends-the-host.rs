#[test]
fn refused_selection_ends_the_host() {
    use bevy::prelude::Messages;
    use std::cell::RefCell;

    // A selection that never arrives, and one that arrives and cannot bind.
    let cases = [
        (
            Err("managed selected data or result unavailable"),
            "managed selected data or result unavailable",
        ),
        (
            Ok(proposal(Mode::Zero)),
            "Host was not started with an explicit gameplay selection",
        ),
    ];
    for (offered, refusal) in cases {
        let reported = RefCell::new(Vec::new());
        let waited = std::cell::Cell::new(false);
        let mut update = host_selection_update(
            || {
                if !waited.replace(true) {
                    return Ok(None);
                }
                offered.map(|plan| {
                    Some(ReviewedSelection {
                        proposal: plan,
                        retained_source: plan.source,
                        minimum_anchor_lead: 300,
                    })
                })
            },
            |result| reported.borrow_mut().push(result),
        );
        let mut world = World::new();
        world.init_resource::<Messages<AppExit>>();

        update(&mut world);
        assert!(world.resource::<Messages<AppExit>>().is_empty());

        update(&mut world);
        update(&mut world);
        assert_eq!(reported.borrow().as_slice(), &[Err(refusal)]);
        let exits: Vec<_> = world
            .resource_mut::<Messages<AppExit>>()
            .drain()
            .collect();
        assert_eq!(exits, [AppExit::error()]);
    }
}
