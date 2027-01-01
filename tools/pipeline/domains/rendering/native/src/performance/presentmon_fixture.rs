use std::fmt::Write;

pub(super) const HEADER: &str = "Application,ProcessID,SwapChainAddress,PresentRuntime,SyncInterval,PresentFlags,AllowsTearing,PresentMode,CPUStartQPC,FrameTime,CPUBusy,CPUWait,DisplayLatency,DisplayedTime,AnimationError,AnimationTime,MsFlipDelay";
pub(super) const PID_A: u32 = 4120;
pub(super) const PID_B: u32 = 4121;
pub(super) const HZ: u64 = 10_000_000;
pub(super) const ORIGIN_QPC: u64 = 9_000_000_000;
pub(super) const START_NS: u64 = 15_000_000_000;
pub(super) const FIRST_QPC: u64 = ORIGIN_QPC + 149_880_000;
pub(super) const TOTAL_ROWS: usize = 3_002;

pub(super) fn row(pid: u32, chain: &str, qpc: u64, displayed: bool) -> String {
    let (latency, duration) = if displayed {
        ("2.0000", "20.0000")
    } else {
        ("NA", "NA")
    };
    format!(
        "wreckshop.exe,{pid},{chain},DXGI,1,0,0,Hardware: Independent Flip,{qpc},20.0000,1.0000,19.0000,{latency},{duration},0.0000,0.0000,0.0000"
    )
}

pub(super) fn series(pid: u32, rows: impl IntoIterator<Item = usize>, dropped: impl Fn(usize) -> bool) -> String {
    let mut csv = format!("{HEADER}\n");
    for index in rows {
        let qpc = FIRST_QPC + index as u64 * 200_000;
        writeln!(csv, "{}", row(pid, "0x00000000000000A1", qpc, !dropped(index)))
            .expect("writing into a String cannot fail");
    }
    csv
}
