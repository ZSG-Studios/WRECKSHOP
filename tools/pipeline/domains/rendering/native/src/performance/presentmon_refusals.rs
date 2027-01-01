use super::presentmon_fixture::{
    FIRST_QPC, HEADER, HZ, ORIGIN_QPC, PID_A, PID_B, START_NS, TOTAL_ROWS, row, series,
};
use crate::timing::{presentation::analyse, presentmon::read};
use anyhow::{Result, ensure};

fn csv(rows: &[String]) -> String {
    format!("{HEADER}\n{}\n", rows.join("\n"))
}

pub(super) fn check() -> Result<()> {
    let first = row(PID_A, "0x00000000000000A1", FIRST_QPC, true);
    let next = row(PID_A, "0x00000000000000A1", FIRST_QPC + 200_000, true);
    let original = csv(&[first.clone(), next.clone()]);
    ensure!(read(&original, PID_A)?.len() == 2, "Refusal setup must parse");

    for (name, bad) in [
        ("wrong PID", csv(&[row(PID_B, "0x00000000000000A1", FIRST_QPC, true)])),
        ("mixed PIDs", csv(&[first.clone(), row(PID_B, "0x00000000000000A1", FIRST_QPC + 200_000, true)])),
        ("mixed swapchains", csv(&[first.clone(), row(PID_A, "0x00000000000000A2", FIRST_QPC + 200_000, true)])),
        ("mixed present runtime", csv(&[first.clone(), next.replacen(",DXGI,", ",D3D9,", 1)])),
        ("missing metric", original.replacen(",DisplayedTime", "", 1)),
        ("unsupported mixed header", original.replacen("CPUStartQPC", "MsBetweenPresents", 1)),
        ("duplicate metric", original.replacen("DisplayedTime", "DisplayLatency", 1)),
        ("missing field", csv(&[first.rsplit_once(',').expect("fixture has fields").0.to_owned()])),
        ("unpaired NA", original.replacen(",2.0000,20.0000,", ",NA,20.0000,", 1)),
        ("invalid QPC", original.replacen(&format!(",{FIRST_QPC},"), ",not-qpc,", 1)),
        ("repeated QPC", csv(&[first.clone(), first.clone()])),
        ("descending QPC", csv(&[next, first])),
    ] {
        ensure!(read(&bad, PID_A).is_err(), "{name} passed the reader");
        ensure!(
            analyse(&bad, PID_A, ORIGIN_QPC, 0, HZ, START_NS).is_err(),
            "{name} was hidden as missing presentation evidence"
        );
    }

    let full = series(PID_A, 0..TOTAL_ROWS, |_| false);
    // 20 ms origin uncertainty lets a display instant cross either window edge.
    let ambiguous = analyse(&full, PID_A, ORIGIN_QPC, 200_000, HZ, START_NS)?;
    ensure!(ambiguous["verdict"] == "Unavailable", "Ambiguous window edges graded: {ambiguous}");

    for (label, rows) in [("before", 1..TOTAL_ROWS), ("after", 0..TOTAL_ROWS - 1)] {
        let incomplete = series(PID_A, rows, |_| false);
        let result = analyse(&incomplete, PID_A, ORIGIN_QPC, 50, HZ, START_NS)?;
        ensure!(result["verdict"] == "Unavailable", "Missing {label} bracket graded: {result}");
    }

    // The value fits in u64 nanoseconds as read, but the upper latency
    // contribution after rounding padding cannot be scaled by i64::MAX.
    let overflow = csv(&[row(PID_A, "0x00000000000000A1", ORIGIN_QPC, true)
        .replacen(",2.0000,20.0000,", ",18446744073709.5516,20.0000,", 1)]);
    let rows = read(&overflow, PID_A)?;
    ensure!(
        rows.len() == 1 && rows[0].latency_ns == Some(18_446_744_073_709_551_600),
        "Overflow control did not reach the analyser with the exact upper latency"
    );
    let refusal = analyse(&overflow, PID_A, ORIGIN_QPC, 0, i64::MAX as u64, 0)
        .expect_err("The upper presentation timestamp must overflow as a controlled error");
    ensure!(
        refusal.to_string() == "Presentation upper timestamp overflow.",
        "Unexpected numeric-overflow refusal: {refusal:#}"
    );

    let predecessor_only = series(PID_A, 0..TOTAL_ROWS - 1, |index| index != 0);
    let incomplete = analyse(&predecessor_only, PID_A, ORIGIN_QPC, 50, HZ, START_NS)?;
    ensure!(
        incomplete["verdict"] == "Unavailable",
        "Empty interior without the post-window witness proved a stall: {incomplete}"
    );
    Ok(())
}
