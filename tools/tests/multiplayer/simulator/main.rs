mod simulator;
#[cfg(test)]
mod cases;

use simulator::{schedule, ConfigV1, BASELINE, SEEDED};
use std::fmt::Write as _;
use std::process::ExitCode;

const IDENTITY_FIELDS: &str =
    r#""name":"wreckshop-test-simulator","version":"0.1.0","schemaVersion":1"#;
const IDS: &[u16] = &[0, 1, 2, 3, 4];

fn result_json(out: &mut String, config: ConfigV1) -> Result<(), simulator::Error> {
    let result = schedule(config, IDS)?;
    write!(out, concat!(
        "{{\"inputs\":{:?},\"tickRateHz\":60,\"config\":{{\"seed\":{},",
        "\"latencyTicks\":{},\"jitterTicks\":{},\"reorderDelayTicks\":{},",
        "\"lossPer10000\":{},\"duplicatePer10000\":{},\"reorderPer10000\":{}}},",
        "\"decisions\":["
    ), IDS, config.seed, config.latency_ticks, config.jitter_ticks, config.reorder_delay_ticks,
        config.loss_per_10000, config.duplicate_per_10000, config.reorder_per_10000
    ).expect("formatting to String cannot fail");
    for (index, row) in result.decisions.iter().enumerate() {
        if index != 0 { out.push(','); }
        let due = row.due.map_or_else(|| String::from("null"), |tick| tick.to_string());
        write!(out, concat!(
            "{{\"eventId\":{},\"sourceTick\":{},\"dropped\":{},\"jitterTicks\":{},",
            "\"duplicateSelected\":{},\"reorderSelected\":{},\"reorderDelayTicks\":{},",
            "\"deliveryTick\":{}}}"
        ), row.id, row.source_tick, row.due.is_none(), row.jitter, row.duplicate_selected,
            row.reorder_selected, row.reorder_delay, due
        ).expect("formatting to String cannot fail");
    }
    out.push_str("],\"deliveries\":[");
    for (index, row) in result.deliveries.iter().enumerate() {
        if index != 0 { out.push(','); }
        write!(out, "{{\"eventId\":{},\"sourceTick\":{},\"deliveryTick\":{},\"copy\":{}}}",
            row.id, row.source_tick, row.delivery_tick, row.copy
        ).expect("formatting to String cannot fail");
    }
    out.push_str("]}");
    Ok(())
}

fn self_test_json() -> Result<String, simulator::Error> {
    let mut out = format!("{{{IDENTITY_FIELDS},\"baseline\":");
    result_json(&mut out, BASELINE)?;
    out.push_str(",\"seeded\":");
    result_json(&mut out, SEEDED)?;
    out.push('}');
    Ok(out)
}

fn main() -> ExitCode {
    let mut args = std::env::args_os().skip(1);
    match (args.next().as_deref(), args.next()) {
        (Some(command), None) if command == "identity" => {
            println!("{{{IDENTITY_FIELDS}}}");
            ExitCode::SUCCESS
        }
        (Some(command), None) if command == "self-test" => match self_test_json() {
            Ok(json) => {
                println!("{json}");
                ExitCode::SUCCESS
            }
            Err(error) => {
                eprintln!("Invalid built-in fixture: {error:?}");
                ExitCode::FAILURE
            }
        },
        _ => {
            eprintln!("Usage: wreckshop-test-simulator identity|self-test");
            ExitCode::from(2)
        }
    }
}
