use std::sync::mpsc::{self, Receiver, Sender};
use std::sync::{Arc, Mutex};

use super::*;

const WAIT_LIMIT: Duration = Duration::from_secs(5);

#[derive(Clone, Default)]
struct CaptureBytes(Arc<Mutex<Vec<u8>>>);

impl CaptureBytes {
    fn text(&self) -> String {
        String::from_utf8(self.0.lock().unwrap().clone()).unwrap()
    }
}

impl Write for CaptureBytes {
    fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
        self.0.lock().unwrap().write(bytes)
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

fn capture_identity(role: Role, process: u64) -> CaptureIdentity {
    CaptureIdentity {
        run_id: 11,
        session_id: 22,
        process,
        role,
    }
}

fn tick_sample(tick: u64, scheduled: u64, completed: u64, debt: u64, work_ms: u64) -> Sample {
    Sample::Tick(Tick {
        tick,
        scheduled,
        completed,
        debt,
        critical_work: Metric::Measured(Duration::from_millis(work_ms)),
    })
}

#[test]
fn paired_stall_records_and_reconciles_tick_debt() {
    let authority_bytes = CaptureBytes::default();
    let client_bytes = CaptureBytes::default();
    let mut authority = Recorder::start_writer(
        authority_bytes.clone(),
        capture_identity(Role::Authority, 31),
    )
    .unwrap();
    let mut client =
        Recorder::start_writer(client_bytes.clone(), capture_identity(Role::Client, 32)).unwrap();

    for (elapsed_ms, sample) in [
        (0, tick_sample(100, 100, 100, 0, 2)),
        (1_000, tick_sample(101, 160, 101, 59, 1_000)),
        (1_100, tick_sample(166, 166, 166, 0, 2)),
    ] {
        assert_eq!(
            authority.record_at(sample, Duration::from_millis(elapsed_ms)),
            RecordStatus::Queued
        );
    }
    assert_eq!(
        client.record_at(
            Sample::Frame(Frame {
                frame: 301,
                epoch: Some(8),
                confirmed_tick: Some(101),
                app_interval: Metric::Measured(Duration::from_secs(1)),
                cpu_time: Metric::Measured(Duration::from_millis(3)),
                input_sample: Metric::Unavailable(Unavailable::NotSampled),
                render_extent: Metric::Measured([1280, 720]),
                output_extent: Metric::Measured([1280, 720]),
                quality_profile: Metric::Measured(2),
                present_interval: Metric::Unavailable(Unavailable::Unsupported),
                gpu_time: Metric::Unavailable(Unavailable::Unsupported),
                display_millihz: Metric::Unavailable(Unavailable::NotSampled),
                input_to_visible: Metric::Unavailable(Unavailable::NotSampled),
            }),
            Duration::from_secs(1),
        ),
        RecordStatus::Queued
    );
    authority.finish().unwrap();
    client.finish().unwrap();

    let authority_trace = authority_bytes.text();
    let mut rows = authority_trace.lines();
    assert_eq!(
        rows.next().unwrap(),
        r#"{"kind":"capture","schemaVersion":1,"runId":11,"sessionId":22,"process":31,"role":"authority"}"#
    );
    let start = rows.next().unwrap();
    let stalled = rows.next().unwrap();
    let recovered = rows.next().unwrap();
    assert_eq!(
        start,
        concat!(
            r#"{"kind":"tick","sequence":1,"elapsedNs":0,"tick":100,"#,
            r#""scheduled":100,"completed":100,"debt":0,"criticalWorkNs":{"value":2000000}}"#
        )
    );
    assert_eq!(
        stalled,
        concat!(
            r#"{"kind":"tick","sequence":2,"elapsedNs":1000000000,"tick":101,"#,
            r#""scheduled":160,"completed":101,"debt":59,"criticalWorkNs":{"value":1000000000}}"#
        )
    );
    assert_eq!(
        recovered,
        concat!(
            r#"{"kind":"tick","sequence":3,"elapsedNs":1100000000,"tick":166,"#,
            r#""scheduled":166,"completed":166,"debt":0,"criticalWorkNs":{"value":2000000}}"#
        )
    );
    assert_eq!(
        rows.next().unwrap(),
        r#"{"kind":"end","attempted":3,"written":3,"droppedRecords":0}"#
    );
    assert_eq!(rows.next(), None);

    reconcile_ticks(start, stalled, 60);
    reconcile_ticks(stalled, recovered, 6);
    let client_trace = client_bytes.text();
    assert_eq!(
        client_trace.lines().collect::<Vec<_>>(),
        [
            r#"{"kind":"capture","schemaVersion":1,"runId":11,"sessionId":22,"process":32,"role":"client"}"#,
            concat!(
                r#"{"kind":"frame","sequence":1,"elapsedNs":1000000000,"frame":301,"epoch":8,"confirmedTick":101,"#,
                r#""appIntervalNs":{"value":1000000000},"cpuTimeNs":{"value":3000000},"#,
                r#""inputSampleNs":{"unavailable":"notSampled"},"renderExtent":{"value":[1280,720]},"#,
                r#""outputExtent":{"value":[1280,720]},"qualityProfile":{"value":2},"#,
                r#""presentIntervalNs":{"unavailable":"unsupported"},"gpuTimeNs":{"unavailable":"unsupported"},"#,
                r#""displayMillihz":{"unavailable":"notSampled"},"inputToVisibleNs":{"unavailable":"notSampled"}}"#
            ),
            r#"{"kind":"end","attempted":1,"written":1,"droppedRecords":0}"#,
        ]
    );
}

fn value(row: &str, name: &str) -> u64 {
    let key = format!("\"{name}\":");
    let (_, suffix) = row.split_once(key.as_str()).unwrap();
    suffix.split([',', '}']).next().unwrap().parse().unwrap()
}

fn reconcile_ticks(before: &str, after: &str, owed: i64) {
    let elapsed_ns = value(after, "elapsedNs") - value(before, "elapsedNs");
    assert_eq!(elapsed_ns * 60, owed as u64 * 1_000_000_000);
    assert_eq!(
        value(after, "scheduled") - value(before, "scheduled"),
        owed as u64
    );
    let completed = value(after, "completed") as i64 - value(before, "completed") as i64;
    let debt_change = value(after, "debt") as i64 - value(before, "debt") as i64;
    assert_eq!(completed + debt_change, owed);
}

struct DelayedSink {
    bytes: CaptureBytes,
    entered: Option<Sender<()>>,
    release: Receiver<()>,
    first_sample: Option<Sender<()>>,
    lines: usize,
}

impl Write for DelayedSink {
    fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
        if let Some(entered) = self.entered.take() {
            entered.send(()).map_err(io::Error::other)?;
            self.release
                .recv_timeout(WAIT_LIMIT)
                .map_err(io::Error::other)?;
        }
        let written = self.bytes.write(bytes)?;
        self.lines += bytes[..written]
            .iter()
            .filter(|&&byte| byte == b'\n')
            .count();
        if self.lines >= 2
            && let Some(first_sample) = self.first_sample.take()
        {
            first_sample.send(()).map_err(io::Error::other)?;
        }
        Ok(written)
    }

    fn flush(&mut self) -> io::Result<()> {
        self.bytes.flush()
    }
}

#[test]
fn stalled_writer_reports_lost_range_without_changing_outcomes() {
    let bytes = CaptureBytes::default();
    let (entered_tx, entered_rx) = mpsc::channel();
    let (release_tx, release_rx) = mpsc::channel();
    let (first_sample_tx, first_sample_rx) = mpsc::channel();
    let sink = DelayedSink {
        bytes: bytes.clone(),
        entered: Some(entered_tx),
        release: release_rx,
        first_sample: Some(first_sample_tx),
        lines: 0,
    };
    let mut recorder = Recorder::start_writer(sink, capture_identity(Role::Authority, 31)).unwrap();
    entered_rx.recv_timeout(WAIT_LIMIT).unwrap();

    let recorded = simulated_lane(|tick| {
        if tick == 4_101 {
            release_tx.send(()).unwrap();
            first_sample_rx.recv_timeout(WAIT_LIMIT).unwrap();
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
    let output = bytes.text();
    let rows: Vec<_> = output.lines().collect();
    assert_eq!(rows.len(), 4_100);
    assert!(rows[1..=4_096].iter().enumerate().all(|(index, row)| {
        row.starts_with(r#"{"kind":"tick","#) && value(row, "sequence") == index as u64 + 1
    }));
    assert_eq!(
        rows[4_097],
        r#"{"kind":"gap","firstSequence":4097,"lastSequence":4100}"#
    );
    assert!(rows[4_098].starts_with(r#"{"kind":"tick","#));
    assert_eq!(value(rows[4_098], "sequence"), 4_101);
    assert_eq!(value(rows[4_098], "tick"), 4_101);
    assert_eq!(
        rows[4_099],
        r#"{"kind":"end","attempted":4101,"written":4097,"droppedRecords":4}"#
    );
}

fn simulated_lane(mut observe_commit: impl FnMut(u64)) -> Vec<i32> {
    let mut position_mm = 0;
    (1..=4_101)
        .map(|tick| {
            position_mm += 10;
            observe_commit(tick);
            position_mm
        })
        .collect()
}
