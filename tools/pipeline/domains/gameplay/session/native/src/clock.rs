//! Exact retired and admitted native points in one clock domain.
use super::{Outcome, Value};

pub fn bits(value: &Value) -> Result<u64, &'static str> {
    let raw = value.as_str().ok_or("missing clock bits")?;
    if raw.len() != 16 || !raw.bytes().all(|b| b.is_ascii_digit() || (b'A'..=b'F').contains(&b)) {
        return Err("invalid clock bits");
    }
    let number = u64::from_str_radix(raw, 16).map_err(|_| "invalid clock bits")?;
    if number >= 0x7ff0_0000_0000_0000 { return Err("expected finite nonnegative seconds"); }
    Ok(number)
}

pub fn before(snapshot: &Value, retired: &Value, admitted: &Value, seq: u64,
              clock: (u64,u64), claim: &[Value;3]) -> Outcome {
    if snapshot["kind"] != "in-force-at-retirement" || snapshot["timerState"] != "active" {
        return Err("snapshot");
    }
    if retired["kind"] != "event-point" || admitted["kind"] != "event-point" {
        return Err("missing event point");
    }
    if admitted["retirementRef"].as_u64() != Some(seq) { return Err("reference differs"); }
    for event in [snapshot, retired, admitted] {
        if clock.0 == 0 || clock.1 == 0 || event["clockInstance"].as_u64() != Some(clock.0)
            || event["clockEpoch"].as_u64() != Some(clock.1) {
            return Err("clock differs");
        }
    }
    let (deadline, r, a) = (&snapshot["deadlineBits"], &retired["bits"], &admitted["bits"]);
    if &claim[0] != deadline || &claim[1] != r || &claim[2] != a {
        return Err("Claim substitutes exact bits under a journal reference");
    }
    // Ordering unsigned binary64 representations is exact on this restricted domain.
    let (deadline, r, a) = (bits(deadline)?, bits(r)?, bits(a)?);
    if r > a || a >= deadline || r >= deadline { return Err("before expiry"); }
    Ok(())
}
