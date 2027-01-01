fn selected_start_fixture(role: steady_initial_start::Role) -> steady_initial_start::OriginalStart {
    steady_initial_start::OriginalStart { steady: true, run: 41, session: 42, role, attempt: 1,
        capture: 43, pid: 44, before_anchor: true, original: true, mounted_pair: false }
}

#[test]
fn steady_initial_dispatch_keeps_selected_role_and_measured_work() {
    use crate::client::initial_window::{MeasuredPrimaryWorkArea, SteadyRole};
    let work = MeasuredPrimaryWorkArea { left: -2600, top: 10, right: 0, bottom: 810,
        dpi: 96, decorated_outer_width: 1300, decorated_outer_height: 760 };
    for role in [steady_initial_start::Role::A, steady_initial_start::Role::B] {
        let original = selected_start_fixture(role);
        let placement = selected_initial_window(&original, || Ok(work)).unwrap();
        assert!(matches!((role, placement.role),
            (steady_initial_start::Role::A, SteadyRole::A) | (steady_initial_start::Role::B, SteadyRole::B)));
        assert_eq!((placement.run, placement.session, placement.capture, placement.attempt, placement.pid),
                   (41, 42, 43, 1, 44));
        let observed = placement.work;
        assert_eq!((observed.left, observed.top, observed.right, observed.bottom, observed.dpi,
                   observed.decorated_outer_width, observed.decorated_outer_height),
                   (-2600, 10, 0, 810, 96, 1300, 760));
    }
}
