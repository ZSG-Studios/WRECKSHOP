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

include!("cases/tests/paired_stall_records_and_reconciles_tick_debt.rs");
include!("cases/tests/backward_stamp_is_reported_as_a_lost_range.rs");
include!("cases/tests/capture_header_places_the_origin_on_the_system_counter.rs");
include!("cases/tests/unavailable_origin_counter_is_not_written_as_zero.rs");

fn value(row: &str, name: &str) -> u64 {
    let key = format!("\"{name}\":");
    let (_, suffix) = row.split_once(key.as_str()).unwrap();
    suffix.split([',', '}']).next().unwrap().parse().unwrap()
}

// The identity bytes stay exact. Only the counter values can differ between runs.
fn check_header(row: &str, process: u64, role: &str) -> Option<()> {
    let prefix = format!(
        r#"{{"kind":"capture","schemaVersion":1,"runId":11,"sessionId":22,"process":{process},"role":"{role}","originQpc":"#
    );
    let origin = row.strip_prefix(prefix.as_str())?.strip_suffix('}')?;
    if !cfg!(windows) {
        return (origin == r#"{"unavailable":"unsupported"}"#).then_some(());
    }
    let (count, gap, hz) = (
        value(origin, "count"),
        value(origin, "gap"),
        value(origin, "hz"),
    );
    let expected = format!(r#"{{"value":{{"count":{count},"gap":{gap},"hz":{hz}}}}}"#);
    (origin == expected && count > 0 && hz > 0).then_some(())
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
    stall_limit: Duration,
    first_sample: Option<Sender<()>>,
    lines: usize,
}

impl Write for DelayedSink {
    fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
        if let Some(entered) = self.entered.take() {
            entered.send(()).map_err(io::Error::other)?;
            self.release
                .recv_timeout(self.stall_limit)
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

pub(crate) fn start_stalled_writer(
    stall_limit: Duration,
) -> (Recorder, impl FnOnce(), impl FnOnce() -> String) {
    let bytes = CaptureBytes::default();
    let (entered_tx, entered_rx) = mpsc::channel();
    let (release_tx, release_rx) = mpsc::channel();
    let (first_sample_tx, first_sample_rx) = mpsc::channel();
    let sink = DelayedSink {
        bytes: bytes.clone(),
        entered: Some(entered_tx),
        release: release_rx,
        stall_limit,
        first_sample: Some(first_sample_tx),
        lines: 0,
    };
    let recorder = Recorder::start_writer(sink, capture_identity(Role::Authority, 31)).unwrap();
    entered_rx.recv_timeout(WAIT_LIMIT).unwrap();
    let resume = move || {
        release_tx.send(()).unwrap();
        first_sample_rx.recv_timeout(WAIT_LIMIT).unwrap();
    };
    (recorder, resume, move || bytes.text())
}

include!("cases/tests/stalled_writer_reports_lost_range_without_changing_outcomes.rs");

pub(crate) fn check_pressure_capture(output: &str, lane_effects: bool) -> Result<(), &'static str> {
    let rows: Vec<_> = output.lines().collect();
    if rows.len() != 4100 {
        return Err("row count");
    }
    if check_header(rows[0], 31, "authority").is_none() {
        return Err("authority identity");
    }

    let neutral_prefix: u64 = if lane_effects { 4090 } else { 4096 };
    for tick in 1..=neutral_prefix {
        let scheduled = if lane_effects && tick <= 4088 {
            tick.div_ceil(8) * 8
        } else {
            tick
        };
        check_pressure_tick(rows[tick as usize], tick, tick, scheduled).ok_or("neutral tick")?;
    }
    if lane_effects {
        for (index, tick) in (4091..=4093).enumerate() {
            let sequence = 4091 + 2 * index;
            check_pressure_tick(rows[sequence], sequence as u64, tick, tick)
                .ok_or("effect tick")?;
            let payload = pressure_payload(rows[sequence + 1], "link", sequence as u64 + 1);
            let expected = format!(
                r#","phase":"effectCommitted","epoch":null,"inputSequence":null,"requestId":{tick},"tick":{tick},"frame":null}}"#
            );
            if payload != Some(expected.as_str()) {
                return Err("effect link");
            }
        }
    }

    if rows[4097] != r#"{"kind":"gap","firstSequence":4097,"lastSequence":4100}"# {
        return Err("loss gap");
    }
    let recovery_tick = if lane_effects { 4096 } else { 4101 };
    check_pressure_tick(rows[4098], 4101, recovery_tick, recovery_tick).ok_or("recovery tick")?;
    if rows[4099] != r#"{"kind":"end","attempted":4101,"written":4097,"droppedRecords":4}"# {
        return Err("loss footer");
    }
    Ok(())
}

fn pressure_payload<'a>(row: &'a str, kind: &str, sequence: u64) -> Option<&'a str> {
    let prefix = format!(r#"{{"kind":"{kind}","sequence":{sequence},"elapsedNs":"#);
    let (elapsed, _) = row.strip_prefix(prefix.as_str())?.split_once(',')?;
    elapsed.parse::<u128>().ok()?;
    row.get(prefix.len() + elapsed.len()..)
}

fn check_pressure_tick(row: &str, sequence: u64, tick: u64, scheduled: u64) -> Option<()> {
    let debt = scheduled - tick;
    let prefix = format!(
        r#","tick":{tick},"scheduled":{scheduled},"completed":{tick},"debt":{debt},"criticalWorkNs":{{"value":"#
    );
    let work = pressure_payload(row, "tick", sequence)?
        .strip_prefix(prefix.as_str())?
        .strip_suffix("}}")?;
    work.parse::<u128>().ok()?;
    Some(())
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
