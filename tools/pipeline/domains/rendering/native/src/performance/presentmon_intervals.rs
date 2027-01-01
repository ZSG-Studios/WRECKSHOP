use super::presentmon_fixture::{
    FIRST_QPC, HEADER, HZ, ORIGIN_QPC, PID_A, PID_B, START_NS, TOTAL_ROWS, row, series,
};
use crate::timing::{presentation::analyse, presentmon::read};
use anyhow::{Context, Result, ensure};
use serde_json::Value;
use std::fmt::Write;

fn grade(csv: &str, pid: u32, origin_gap: u64) -> Result<Value> {
    analyse(csv, pid, ORIGIN_QPC, origin_gap, HZ, START_NS)
}

fn count(result: &Value, field: &str) -> Result<u64> {
    result[field].as_u64().with_context(|| format!("Missing presentation count {field}"))
}

pub(super) fn check() -> Result<()> {
    // Display instants are -10 ms, +10 ms, ..., +60,010 ms relative to the window.
    // The first five-microsecond origin bracket cannot change membership or grade.
    let first = series(PID_A, 0..TOTAL_ROWS, |_| false);
    let samples = read(&first, PID_A)?;
    ensure!(
        samples.len() == TOTAL_ROWS
            && samples.first().is_some_and(|row| row.cpu_qpc == FIRST_QPC
                && row.latency_ns == Some(2_000_000) && row.displayed_ns == Some(20_000_000)),
        "Unified QPC samples or latency conversion differ"
    );
    let pass = grade(&first, PID_A, 50)?;
    // The first post-window event proves coverage but contributes no completed interval.
    let intervals = count(&pass, "samples")?;
    ensure!(
        pass["verdict"] == "Pass" && intervals == 3_000
            && count(&pass, "onTime")? == intervals
            && (20_000_000..=20_001_000).contains(&count(&pass, "worstNs")?),
        "Regular 60-second presentation series did not grade exactly: {pass}"
    );

    let second = series(PID_B, 0..TOTAL_ROWS, |index| (1_000..1_009).contains(&index));
    let second_samples = read(&second, PID_B)?;
    ensure!(
        second_samples.len() == TOTAL_ROWS
            && second_samples[1_000].latency_ns.is_none()
            && second_samples[1_000].displayed_ns.is_none(),
        "Dropped display rows must remain represented as undisplayed"
    );
    let dropped = grade(&second, PID_B, 50)?;
    ensure!(
        dropped["verdict"] == "Fail" && count(&dropped, "samples")? == intervals - 9
            && count(&dropped, "onTime")? == intervals - 10
            && count(&dropped, "worstNs")? >= 199_999_900,
        "Independent PID lost its 200 ms displayed-event gap: {dropped}"
    );

    for (label, omitted) in [("opening", 1..10), ("closing", 2_992..3_001)] {
        let csv = series(PID_A, (0..TOTAL_ROWS).filter(|row| !omitted.contains(row)), |_| false);
        let failed = grade(&csv, PID_A, 50)?;
        ensure!(
            failed["verdict"] == "Fail" && count(&failed, "worstNs")? > 100_000_000,
            "{label} gap escaped the presentation stall gate: {failed}"
        );
        let (field, kind, from, through) = if label == "opening" {
            ("openingEdgeNs", "openingEdge", FIRST_QPC, FIRST_QPC + 10 * 200_000)
        } else {
            ("closingEdgeNs", "closingEdge", FIRST_QPC + 2_991 * 200_000, FIRST_QPC + 3_001 * 200_000)
        };
        let bound = &failed[field];
        let lower = count(bound, "lower")?;
        let upper = count(bound, "upper")?;
        ensure!(
            (189_994_000..=190_000_000).contains(&lower)
                && (190_000_000..=190_006_000).contains(&upper),
            "{label} edge bound did not retain the independent 190 ms stall: {failed}"
        );
        let stalls = failed["stalls"].as_array().context("Missing presentation stall evidence")?;
        ensure!(
            stalls.iter().filter(|stall| stall["kind"] == kind
                && stall["fromCpuQpc"] == from && stall["throughCpuQpc"] == through
                && &stall["gapNs"] == bound && stall["certain"] == true).count() == 1,
            "{label} edge did not emit its own certain stall witness: {failed}"
        );
    }

    // Forty separate 40 ms gaps violate 99%, without any 100 ms stall.
    let misses = series(PID_A, 0..TOTAL_ROWS, |index| (100..180).contains(&index) && index % 2 == 0);
    let failed = grade(&misses, PID_A, 50)?;
    ensure!(
        failed["verdict"] == "Fail" && count(&failed, "samples")? == intervals - 40
            && count(&failed, "onTime")? == intervals - 80
            && (40_000_000..=40_001_000).contains(&count(&failed, "worstNs")?),
        "The on-time percentage could be bypassed without a stall: {failed}"
    );

    // Delay isolated displays by 15 ms: a 35 ms miss followed by a 5 ms interval,
    // leaving all 3,000 intervals and both endpoint witnesses in place.
    for (miss_count, expected) in [(30, "Pass"), (31, "Fail")] {
        let mut csv = format!("{HEADER}\n");
        for index in 0..TOTAL_ROWS {
            let delayed = (100..100 + 2 * miss_count).contains(&index) && index % 2 == 0;
            let qpc = FIRST_QPC + index as u64 * 200_000 + if delayed { 150_000 } else { 0 };
            writeln!(csv, "{}", row(PID_A, "0x00000000000000A1", qpc, true))?;
        }
        let result = grade(&csv, PID_A, 50)?;
        ensure!(
            result["verdict"] == expected && count(&result, "samples")? == 3_000
                && count(&result, "onTime")? == 3_000 - miss_count as u64
                && (35_000_000..=35_001_000).contains(&count(&result, "worstNs")?),
            "{miss_count} exact misses did not grade {expected}: {result}"
        );
    }

    // Four consecutive NA rows leave a nominal 100 ms interval. The retained
    // precision and one-tick bands make its lower and upper bounds disagree.
    let csv = series(PID_A, 0..TOTAL_ROWS, |index| (1_000..1_004).contains(&index));
    let straddle = grade(&csv, PID_A, 50)?;
    ensure!(
        straddle["verdict"] == "Unavailable"
            && count(&straddle, "samples")? == 2_996
            && count(&straddle, "onTime")? == 2_995
            && count(&straddle, "worstLowerNs")? < 100_000_000
            && count(&straddle, "worstNs")? > 100_000_000,
        "The 100 ms interval straddle should be undecidable: {straddle}"
    );

    // This later row can trade order with the original successor, but both
    // display instants are definitely outside the proved window.
    let mut suffix = first.clone();
    let tail_qpc = FIRST_QPC + (TOTAL_ROWS - 1) as u64 * 200_000 + 1;
    writeln!(suffix, "{}", row(PID_A, "0x00000000000000A1", tail_qpc, true))?;
    let suffix_grade = grade(&suffix, PID_A, 50)?;
    ensure!(
        suffix_grade["verdict"] == "Pass" && suffix_grade["samples"] == pass["samples"]
            && suffix_grade["onTime"] == pass["onTime"] && suffix_grade["worstNs"] == pass["worstNs"],
        "Redundant post-window ordering uncertainty altered the proof: {suffix_grade}"
    );

    // Keep CPU order increasing but make a row after the post witness display
    // on or inside the closing edge by changing only DisplayLatency.
    let mut early_post = series(PID_A, 0..TOTAL_ROWS - 1, |_| false);
    let chain = "0x00000000000000A1";
    let post_cpu = tail_qpc - 100_001;
    let post = row(PID_A, chain, post_cpu, true).replace(",2.0000,20.0000,", ",12.0000,20.0000,");
    writeln!(early_post, "{post}")?;
    let later_cpu = post_cpu + 1;
    let mut edge = early_post.clone();
    writeln!(edge, "{}", row(PID_A, chain, later_cpu, true))?;
    let boundary = grade(&edge, PID_A, 50)?;
    ensure!(
        boundary["verdict"] == "Unavailable"
            && boundary["reason"] == "A displayed event can cross a window boundary.",
        "Post witness hid a boundary-straddling row: {boundary}"
    );

    let reentry = row(PID_A, chain, later_cpu, true).replace(",2.0000,20.0000,", ",1.0000,20.0000,");
    writeln!(early_post, "{reentry}")?;
    let error = grade(&early_post, PID_A, 50).expect_err("Post witness hid definite re-entry");
    ensure!(error.to_string() == "Displayed events re-enter an earlier window partition.",
        "Wrong post-witness re-entry refusal: {error}");


    let empty = series(PID_A, 0..TOTAL_ROWS, |index| (1..TOTAL_ROWS - 1).contains(&index));
    let stall = grade(&empty, PID_A, 50)?;
    ensure!(
        stall["verdict"] == "Fail" && count(&stall, "samples")? == 0
            && count(&stall, "worstNs")? == 60_000_000_000,
        "A lossless window bracketed across an empty interior did not prove a 60 s stall: {stall}"
    );
    Ok(())
}
