enum FullDisplayCatchUp {
    Batched,
    SingleVisits,
    MissingCheckpoint,
}

#[test]
fn full_display_wake_and_application_survive_a_multi_tick_update() {
    for case in [
        FullDisplayCatchUp::Batched,
        FullDisplayCatchUp::SingleVisits,
        FullDisplayCatchUp::MissingCheckpoint,
    ] {
        check_full_display_catch_up(case);
    }
}
