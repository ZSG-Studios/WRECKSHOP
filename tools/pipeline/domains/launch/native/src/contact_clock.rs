//! A single supervised observer spans one ContactDenial reservation. Its
//! random labels identify these observations only, never a machine or boot.
use crate::record;
use std::{env, fs, io, path::Path, process, thread, time::{Duration, Instant}};

#[link(name = "kernel32")]
unsafe extern "system" {
    fn QueryPerformanceFrequency(output: *mut i64) -> i32;
    fn QueryPerformanceCounter(output: *mut i64) -> i32;
}

#[link(name = "bcrypt")]
unsafe extern "system" {
    fn BCryptGenRandom(algorithm: *mut std::ffi::c_void, output: *mut u8, len: u32, flags: u32) -> i32;
}

pub(super) fn sample() -> io::Result<(i64, i64)> {
    let (mut hz, mut raw) = (0, 0);
    // SAFETY: Both outputs are writable LARGE_INTEGER values for the duration of each call.
    let observed = unsafe {
        QueryPerformanceFrequency(&mut hz) != 0 && QueryPerformanceCounter(&mut raw) != 0
    };
    if !observed || hz <= 0 || raw <= 0 {
        return Err(io::Error::other("QPC unavailable"));
    }
    Ok((hz, raw))
}

fn labels() -> io::Result<(u128, u64)> {
    let mut bytes = [0_u8; 24];
    // SAFETY: BCRYPT_USE_SYSTEM_PREFERRED_RNG uses a null algorithm handle
    // and writes at most the supplied buffer length. No persistent identity.
    let status = unsafe {
        BCryptGenRandom(std::ptr::null_mut(), bytes.as_mut_ptr(), bytes.len() as u32, 2)
    };
    if status < 0 { return Err(io::Error::other("observer labels unavailable")); }
    let observation = u128::from_le_bytes(bytes[..16].try_into().unwrap());
    // Retain an exact positive integer across the public Lua and JSON readers.
    let token = u64::from_le_bytes(bytes[16..].try_into().unwrap()) & ((1 << 48) - 1);
    if observation == 0 || token == 0 { return Err(io::Error::other("empty observer label")); }
    Ok((observation, token))
}

fn label(value: &str) -> bool {
    value.len() == 32 && value.bytes().all(|c| c.is_ascii_hexdigit())
}

fn wait_for(file: &Path, limit: Instant) -> io::Result<()> {
    while !file.try_exists()? {
        if Instant::now() >= limit { return Err(io::Error::other("contact observation expired")); }
        thread::sleep(Duration::from_millis(15));
    }
    Ok(())
}

pub fn observe(dir: &Path, reservation: &str) -> io::Result<()> {
    let root = env::current_dir()?.join(".data/validation/launch");
    let run = dir.parent().ok_or_else(|| io::Error::other("missing launch reservation"))?;
    if run.parent() != Some(root.as_path()) || dir != run.join("contact-clock") || !label(reservation) {
        return Err(io::Error::other("invalid clock observation location"));
    }
    // The existing supervisor publishes the original running marker atomically
    // and owns this process's deadline, cancellation and log drain.
    let pid = process::id();
    let running = dir.join("running.json");
    let terminal = dir.join("terminal.request");
    // Bound even a missing marker by the existing maximum session duration.
    // This timeout clock does not contribute any evidence to the QPC samples.
    let limit = Instant::now() + Duration::from_secs(3600);
    wait_for(&running, limit)?;
    let marker = fs::read_to_string(&running)?;
    let suffix = format!("\",\"pid\":{pid}}}\n");
    let capture = marker.strip_prefix("{\"schema\":1,\"capture\":\"")
        .and_then(|text| text.strip_suffix(suffix.as_str())).filter(|value| label(value))
        .ok_or_else(|| io::Error::other("unbound observer process"))?;
    if terminal.try_exists()? { return Err(io::Error::other("premature terminal request")); }
    let (id, token) = labels()?;
    let (frequency, first) = sample()?;
    let row = |phase: &str, counter: i64| format!(
        concat!(r#"{{"schema":1,"platform":"Windows","clock":"QPC","phase":"{}","reservation":"{}","#,
                r#""capture":"{}","pid":{},"observation":"{:032x}","token":{},"frequency":{},"counter":"{}"}}"#),
        phase, reservation, capture, pid, id, token, frequency, counter);
    let start = row("start", first);
    record(dir, "clock-start.json", &start)?;
    wait_for(&terminal, limit)?;
    if fs::read_to_string(&terminal)? != format!("{capture}:{id:032x}")
        || fs::read_to_string(&running)? != marker
        || fs::read_to_string(dir.join("clock-start.json"))? != format!("{start}\n")
    {
        return Err(io::Error::other("changed clock observation"));
    }
    let (current, last) = sample()?;
    if current != frequency || last <= first {
        return Err(io::Error::other("QPC continuity unavailable"));
    }
    record(dir, "clock-terminal.json", &row("terminal", last))
}
