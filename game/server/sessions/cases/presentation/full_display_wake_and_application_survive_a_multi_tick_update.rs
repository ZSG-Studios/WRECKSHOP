#[test]
fn full_display_wake_and_application_survive_a_multi_tick_update() {
    for retain_checkpoint in [true, false] {
        check_full_display_catch_up(retain_checkpoint);
    }
}
