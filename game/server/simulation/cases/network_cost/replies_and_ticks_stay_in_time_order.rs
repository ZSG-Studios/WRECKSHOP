#[test]
fn replies_and_ticks_stay_in_time_order() {
    fn hold_reply(recorder: Option<Res<Recorder>>, mut pending: ResMut<PendingTicks>) {
        use crate::shared::diagnostics::{Link, LinkPhase};
        if let Some(recorder) = recorder {
            pending.hold(
                recorder.elapsed(),
                Sample::Link(Link {
                    phase: LinkPhase::WorkerReply,
                    epoch: None,
                    input_sequence: None,
                    request_id: None,
                    tick: None,
                    frame: None,
                }),
            );
        }
    }
    let work = capture("replies", |app| {
        app.add_systems(FixedUpdate, hold_reply);
        step(app, TICK_DURATION * 2);
    });
    // `capture` refuses a gap row and a stamp that falls.
    assert_eq!(work.len(), 2);
}
