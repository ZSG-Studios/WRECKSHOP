use std::io::{self, Write};
use std::time::Duration;

use super::{
    CaptureIdentity, Frame, Link, LinkPhase, Metric, Record, Role, Sample, Tick, Unavailable,
};

pub(super) fn header(output: &mut impl Write, identity: CaptureIdentity) -> io::Result<()> {
    let role = match identity.role {
        Role::Authority => "authority",
        Role::Client => "client",
    };
    writeln!(
        output,
        "{{\"kind\":\"capture\",\"schemaVersion\":1,\"runId\":{},\"sessionId\":{},\"process\":{},\"role\":\"{role}\"}}",
        identity.run_id, identity.session_id, identity.process,
    )
}

pub(super) fn sample(output: &mut impl Write, record: &Record) -> io::Result<()> {
    let kind = match &record.sample {
        Sample::D29ScriptLoaded { .. } => "gameScriptLoaded",
        Sample::GamePeerConnected { .. } => "gamePeerConnected",
        Sample::GamePeerAmbiguous => "gamePeerAmbiguous",
        Sample::Tick(_) => "tick",
        Sample::Frame(_) => "frame",
        Sample::Link(_) => "link",
    };
    write!(
        output,
        "{{\"kind\":\"{kind}\",\"sequence\":{},\"elapsedNs\":{}",
        record.sequence,
        record.elapsed.as_nanos(),
    )?;
    #[cfg(all(windows, debug_assertions))]
    if let Some(at) = record.h11_qpc {
        write!(output, ",\"h11Qpc\":{at}")?;
    }
    match &record.sample {
        Sample::GamePeerConnected {
            local_entity,
            local_id,
        } => write!(
            output,
            ",\"localEntity\":{local_entity},\"localId\":{local_id}"
        )?,
        Sample::D29ScriptLoaded {
            host_process,
            sha256,
        } => {
            write!(output, ",\"hostProcess\":{host_process},\"sha256\":\"")?;
            for byte in sha256 {
                write!(output, "{byte:02X}")?;
            }
            write!(output, "\"")?;
        }
        Sample::GamePeerAmbiguous => {}
        Sample::Tick(tick) => write_tick(output, tick)?,
        Sample::Frame(frame) => write_frame(output, frame)?,
        Sample::Link(link) => write_link(output, link)?,
    }
    writeln!(output, "}}")
}

fn write_tick(output: &mut impl Write, tick: &Tick) -> io::Result<()> {
    write!(
        output,
        ",\"tick\":{},\"scheduled\":{},\"completed\":{},\"debt\":{}",
        tick.tick, tick.scheduled, tick.completed, tick.debt,
    )?;
    metric(output, "criticalWorkNs", &tick.critical_work, duration)
}

fn write_frame(output: &mut impl Write, frame: &Frame) -> io::Result<()> {
    write!(output, ",\"frame\":{}", frame.frame)?;
    optional_id(output, "epoch", frame.epoch)?;
    optional_id(output, "confirmedTick", frame.confirmed_tick)?;
    metric(output, "appIntervalNs", &frame.app_interval, duration)?;
    metric(output, "cpuTimeNs", &frame.cpu_time, duration)?;
    metric(output, "inputSampleNs", &frame.input_sample, duration)?;
    metric(output, "renderExtent", &frame.render_extent, extent)?;
    metric(output, "outputExtent", &frame.output_extent, extent)?;
    metric(output, "qualityProfile", &frame.quality_profile, integer)?;
    metric(
        output,
        "presentIntervalNs",
        &frame.present_interval,
        duration,
    )?;
    metric(output, "gpuTimeNs", &frame.gpu_time, duration)?;
    metric(output, "displayMillihz", &frame.display_millihz, integer)?;
    metric(
        output,
        "inputToVisibleNs",
        &frame.input_to_visible,
        duration,
    )
}

fn write_link(output: &mut impl Write, link: &Link) -> io::Result<()> {
    let phase = match link.phase {
        LinkPhase::Input => "input",
        LinkPhase::HostInput => "hostInput",
        LinkPhase::WorkerReply => "workerReply",
        LinkPhase::EffectCommitted => "effectCommitted",
        LinkPhase::ClientConfirmed => "clientConfirmed",
    };
    write!(output, ",\"phase\":\"{phase}\"")?;
    optional_id(output, "epoch", link.epoch)?;
    optional_id(output, "inputSequence", link.input_sequence)?;
    optional_id(output, "requestId", link.request_id)?;
    optional_id(output, "tick", link.tick)?;
    optional_id(output, "frame", link.frame)
}

fn optional_id(output: &mut impl Write, name: &str, value: Option<u64>) -> io::Result<()> {
    match value {
        Some(value) => write!(output, ",\"{name}\":{value}"),
        None => write!(output, ",\"{name}\":null"),
    }
}

fn metric<T, W: Write>(
    output: &mut W,
    name: &str,
    metric: &Metric<T>,
    write_value: impl FnOnce(&mut W, &T) -> io::Result<()>,
) -> io::Result<()> {
    write!(output, ",\"{name}\":{{")?;
    match metric {
        Metric::Measured(value) => {
            output.write_all(b"\"value\":")?;
            write_value(output, value)?;
        }
        Metric::Unavailable(reason) => {
            let reason = match reason {
                Unavailable::NotSampled => "notSampled",
                Unavailable::Unsupported => "unsupported",
                Unavailable::NotApplicable => "notApplicable",
                Unavailable::Pending => "pending",
                Unavailable::Disabled => "disabled",
            };
            write!(output, "\"unavailable\":\"{reason}\"")?;
        }
    }
    write!(output, "}}")
}

fn duration(output: &mut impl Write, value: &Duration) -> io::Result<()> {
    write!(output, "{}", value.as_nanos())
}

fn extent(output: &mut impl Write, [width, height]: &[u32; 2]) -> io::Result<()> {
    write!(output, "[{width},{height}]")
}

fn integer(output: &mut impl Write, value: &u32) -> io::Result<()> {
    write!(output, "{value}")
}

pub(super) fn gap(output: &mut impl Write, previous: u64, through: u64) -> io::Result<()> {
    if through > previous {
        writeln!(
            output,
            "{{\"kind\":\"gap\",\"firstSequence\":{},\"lastSequence\":{through}}}",
            previous + 1,
        )?;
    }
    Ok(())
}

pub(super) fn end(output: &mut impl Write, attempted: u64, written: u64) -> io::Result<()> {
    writeln!(
        output,
        "{{\"kind\":\"end\",\"attempted\":{attempted},\"written\":{written},\"droppedRecords\":{}}}",
        attempted - written,
    )
}

#[cfg(test)]
mod peer_wire_tests {
    use super::*;
    #[test]
    fn committed_game_peer_row_preserves_full_width_identity() {
        let record = Record {
            #[cfg(all(windows, debug_assertions))]
            h11_qpc: None,
            sequence: 1,
            elapsed: Duration::ZERO,
            sample: Sample::GamePeerConnected {
                local_entity: u64::MAX,
                local_id: u64::MAX,
            },
        };
        let mut out = Vec::new();
        sample(&mut out, &record).unwrap();
        assert_eq!(
            String::from_utf8(out).unwrap(),
            "{\"kind\":\"gamePeerConnected\",\"sequence\":1,\"elapsedNs\":0,\"localEntity\":18446744073709551615,\"localId\":18446744073709551615}\n"
        );
    }
    #[test]
    fn ambiguous_game_peer_row_contains_no_inferred_identity() {
        let record = Record {
            #[cfg(all(windows, debug_assertions))]
            h11_qpc: None,
            sequence: 2,
            elapsed: Duration::ZERO,
            sample: Sample::GamePeerAmbiguous,
        };
        let mut out = Vec::new();
        sample(&mut out, &record).unwrap();
        assert_eq!(
            String::from_utf8(out).unwrap(),
            "{\"kind\":\"gamePeerAmbiguous\",\"sequence\":2,\"elapsedNs\":0}\n"
        );
    }
}

#[cfg(all(test, windows, debug_assertions))]
mod script_load_wire_tests {
    use super::*;
    #[test]
    fn original_script_row_retains_host_digest_and_record_sequence() {
        let record = Record {
            h11_qpc: None,
            sequence: 9,
            elapsed: Duration::ZERO,
            sample: Sample::D29ScriptLoaded {
                host_process: u64::MAX,
                sha256: [1; 32],
            },
        };
        let mut output = Vec::new();
        sample(&mut output, &record).unwrap();
        assert_eq!(
            String::from_utf8(output).unwrap(),
            format!(
                "{{\"kind\":\"gameScriptLoaded\",\"sequence\":9,\"elapsedNs\":0,\"hostProcess\":18446744073709551615,\"sha256\":\"{}\"}}\n",
                "01".repeat(32)
            )
        );
    }
}
