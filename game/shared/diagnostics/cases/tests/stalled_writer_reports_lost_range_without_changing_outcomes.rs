#[test]
fn stalled_writer_reports_lost_range_without_changing_outcomes() {
    let (mut recorder, resume, read) = start_stalled_writer(WAIT_LIMIT);
    let mut resume = Some(resume);
    let recorded = simulated_lane(|tick| {
        if tick == 4_101 {
            resume.take().unwrap()();
        }
        let expected = match tick {
            4_097..=4_100 => RecordStatus::Dropped,
            _ => RecordStatus::Queued,
        };
        assert_eq!(
            recorder.record(tick_sample(tick, tick, tick, 0, 1)),
            expected
        );
    });
    recorder.finish().unwrap();

    assert_eq!(recorded, simulated_lane(|_| {}));
    assert_eq!(recorded.last(), Some(&41_010));
    check_pressure_capture(&read(), false).unwrap();
}
