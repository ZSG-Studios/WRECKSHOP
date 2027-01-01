//! Inactive selected Start companion. The existing approved Start owner supplies
//! the typed request and its independently scoped placement; metadata grants no authority.
use crate::client::initial_window::{InitialWindow, SteadyRole};
use super::ClientConfig;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Variant { OriginalSteadyLeft, OriginalSteadyRight }
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Role { A, B }
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Request {
    pub variant: Variant,
    pub run: u64,
    pub session: u64,
    pub role: Role,
    pub attempt: u32,
    pub identity: u64,
    pub width: u32,
    pub height: u32,
}
/// Actual selected Start context, not values copied from the request.
pub(crate) struct OriginalStart {
    pub steady: bool,
    pub run: u64,
    pub session: u64,
    pub role: Role,
    pub attempt: u32,
    pub capture: u64,
    pub pid: u32,
    pub before_anchor: bool,
    pub original: bool,
    pub mounted_pair: bool,
}

// No filesystem, environment, new argument, geometry calculation or process start.
fn verify(request: Request, start: &OriginalStart, placement: &InitialWindow)
    -> Result<(), String>
{
    let (variant, role) = match start.role {
        Role::A => (Variant::OriginalSteadyLeft, SteadyRole::A),
        Role::B => (Variant::OriginalSteadyRight, SteadyRole::B),
    };
    if !start.steady || !start.before_anchor || !start.original || start.mounted_pair
        || start.attempt != 1 || start.pid == 0
        || start.run == 0 || start.session == 0 || start.capture == 0
        || request.variant != variant || request.role != start.role
        || request.attempt != 1 || request.run != start.run
        || request.session != start.session || request.identity != start.capture
        || request.width != 1280 || request.height != 720
        || placement.run != start.run || placement.session != start.session
        || placement.capture != start.capture || !matches!((placement.role, role),
            (SteadyRole::A, SteadyRole::A) | (SteadyRole::B, SteadyRole::B))
        || placement.attempt != 1 || placement.pid != start.pid
        || start.pid != std::process::id()
    {
        return Err("Selected Steady initial Start binding differs".into());
    }
    Ok(())
}

/// Called only at the existing selected original Start dispatch, before Client
/// construction. A consumed placement is supplied by the independently approved
/// work-area/layout owner. Request absence preserves the exact ordinary entry.
/// Selection errors propagate; never silently downgrade a selected request.
pub(crate) fn run(
    config: ClientConfig,
    request: Option<Request>,
    original: &OriginalStart,
    approved_placement: Option<InitialWindow>,
) -> Result<(), String> {
    match select(request, original, approved_placement)? {
        None => crate::client::run(config),
        Some(placement) => crate::client::run_steady_initial_window(config, placement),
    }
}
fn select(request: Option<Request>, original: &OriginalStart,
    approved_placement: Option<InitialWindow>) -> Result<Option<InitialWindow>, String>
{
    match (request, approved_placement) {
        (None, None) => Ok(None),
        (Some(request), Some(placement)) => {
            verify(request, original, &placement)?;
            Ok(Some(placement))
        }
        _ => Err("Selected Steady initial Start companion missing".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::client::initial_window::MeasuredPrimaryWorkArea;

    fn fixture(role: Role) -> (Request, OriginalStart, InitialWindow) {
        let (variant, steady_role) = match role {
            Role::A => (Variant::OriginalSteadyLeft, SteadyRole::A),
            Role::B => (Variant::OriginalSteadyRight, SteadyRole::B),
        };
        (Request { variant, run: 11, session: 12, role, attempt: 1,
            identity: 13, width: 1280, height: 720 },
         OriginalStart { steady: true, run: 11, session: 12, role, attempt: 1,
            capture: 13, pid: std::process::id(), before_anchor: true,
            original: true, mounted_pair: false },
         InitialWindow { run: 11, session: 12, capture: 13, role: steady_role,
            attempt: 1, pid: std::process::id(), work: MeasuredPrimaryWorkArea {
                left: 0, top: 0, right: 2560, bottom: 1440, dpi: 96,
                decorated_outer_width: 1296, decorated_outer_height: 759,
            } })
    }
    include!("cases/steady_initial_start/absent_selection_preserves_default_and_partial_selection_refuses.rs");
    include!("cases/steady_initial_start/exact_original_roles_accept_without_starting_a_client.rs");
    include!("cases/steady_initial_start/crossed_and_nonoriginal_start_bindings_refuse.rs");
}

// Same pure nomination grammar is compiled by the supervisor and the game.
#[path = "../../../tools/pipeline/domains/launch/native/src/steady_initial_protocol.rs"]
mod protocol;

pub(crate) struct SelectedOriginal {
    pub request: Request,
    pub original: OriginalStart,
    pub created: u64,
    pub supervisor_pid: u32,
    pub native_capture: String,
}
#[repr(C)]
#[derive(Default)]
struct FileTime {low:u32,high:u32}
#[link(name="kernel32")]
unsafe extern "system" {
    fn GetStdHandle(kind:u32)->*mut std::ffi::c_void;
    fn GetFileType(handle:*mut std::ffi::c_void)->u32;
    fn PeekNamedPipe(handle:*mut std::ffi::c_void,buffer:*mut std::ffi::c_void,
        size:u32,read:*mut u32,available:*mut u32,left:*mut u32)->i32;
    fn GetNamedPipeServerProcessId(handle:*mut std::ffi::c_void,pid:*mut u32)->i32;
    fn GetCurrentProcess()->*mut std::ffi::c_void;
    fn GetProcessTimes(handle:*mut std::ffi::c_void,created:*mut FileTime,
        exited:*mut FileTime,kernel:*mut FileTime,user:*mut FileTime)->i32;
}
fn original_id(name:&str)->Result<u64,String> {
    let value=std::env::var(name).map_err(|_|"Initial Steady original identity missing")?;
    let id=value.parse::<u64>().map_err(|_|"Initial Steady original identity malformed")?;
    if id==0 || id.to_string()!=value {return Err("Initial Steady original identity malformed".into());}
    Ok(id)
}
fn bind_delivery(d:protocol::Delivery,pid:u32,created:u64,pipe_owner:u32,
    live:[u64;3],capture:[u64;3])->Result<SelectedOriginal,String> {
    let n=d.nomination;
    if d.pid!=pid || d.created!=created || d.supervisor!=pipe_owner
        || created==0 || pipe_owner==0 || pipe_owner==pid
        || live!=[n.run,n.run,n.capture()] || capture!=live {
        return Err("Initial Steady child delivery identity differs".into());
    }
    let role=match n.role {protocol::Role::A=>Role::A,protocol::Role::B=>Role::B};
    Ok(SelectedOriginal {
        request:Request {variant:match role {Role::A=>Variant::OriginalSteadyLeft,
            Role::B=>Variant::OriginalSteadyRight},run:n.run,session:n.run,role,attempt:1,
            identity:n.capture(),width:1280,height:720},
        // These flags follow only the selected original native mode and its
        // validated original Start, not the child's environment variables.
        original:OriginalStart {steady:true,run:n.run,session:n.run,role,attempt:1,
            capture:n.capture(),pid,before_anchor:true,original:true,mounted_pair:false},
        created:d.created,supervisor_pid:d.supervisor,native_capture:d.native_capture,
    })
}
/// J22 calls once on the actual Join before any competing selection or Client
/// construction. None preserves ordinary entry. A selected error must propagate.
pub(crate) fn take(config:&ClientConfig)->Result<Option<SelectedOriginal>,String> {
    use std::io::Read;
    static CONSUMED:std::sync::atomic::AtomicBool=std::sync::atomic::AtomicBool::new(false);
    if CONSUMED.load(std::sync::atomic::Ordering::SeqCst) {
        return Err("Initial Steady bootstrap already consumed".into());
    }
    // Peek only the existing inherited stdin. Do not open a path, look up a
    // process or wait for input. Ordinary NUL/console/unrelated stdin is untouched.
    let handle=unsafe {GetStdHandle((-10_i32) as u32)};
    if unsafe {GetFileType(handle)}!=3 {return Ok(None);}
    let mut prefix=[0u8;32];
    let (mut read,mut available)=(0,0);
    if unsafe {PeekNamedPipe(handle,prefix.as_mut_ptr().cast(),prefix.len() as u32,
        &mut read,&mut available,std::ptr::null_mut())}==0 {return Ok(None);}
    let prefix=&prefix[..read as usize];
    if !prefix.starts_with(protocol::MAGIC.as_bytes()) {
        if !prefix.is_empty() && protocol::MAGIC.as_bytes().starts_with(prefix) {
            return Err("Initial Steady bootstrap incomplete".into());
        }
        return Ok(None);
    }
    if CONSUMED.swap(true,std::sync::atomic::Ordering::SeqCst) {
        return Err("Initial Steady bootstrap already consumed".into());
    }
    if available as usize>protocol::LIMIT {return Err("Initial Steady bootstrap oversized".into());}
    let mut owner=0;
    if unsafe {GetNamedPipeServerProcessId(handle,&mut owner)}==0 {
        return Err("Initial Steady original pipe owner unavailable".into());
    }
    // The suspended-child producer has written and closed the sole writer
    // before resume. Read exactly the already available bytes, without waiting
    // for EOF or allowing an open input stream to stall ordinary startup.
    let mut raw=vec![0;available as usize];
    std::io::stdin().lock().read_exact(&mut raw)
        .map_err(|_|"Initial Steady bootstrap read failed")?;
    let d=protocol::Delivery::parse(std::str::from_utf8(&raw)
        .map_err(|_|"Initial Steady bootstrap UTF8 differs")?).map_err(str::to_owned)?;
    let [mut created,mut exited,mut kernel,mut user]=[FileTime::default(),FileTime::default(),FileTime::default(),FileTime::default()];
    if unsafe {GetProcessTimes(GetCurrentProcess(),&mut created,&mut exited,&mut kernel,&mut user)}==0 {
        return Err("Initial Steady child creation unavailable".into());
    }
    if config.experience!="movement" || config.script.is_none()
        || ["WRECKSHOP_LIVE_TRACE","WRECKSHOP_CLIENT_QUIT_FILE"].iter()
            .any(|k|std::env::var_os(k).is_none_or(|v|v.is_empty()))
        || ["WRECKSHOP_FRAME_CONTROL","WRECKSHOP_PAIRED_READY","WRECKSHOP_H11_SELECTION",
            "WRECKSHOP_ORDINARY_FULL_SELECTION","WRECKSHOP_CONTACT_DENIAL_SELECTION"].iter()
            .any(|k|std::env::var_os(k).is_some()) {
        return Err("Initial Steady child requires its original ordinary Start".into());
    }
    let live=[original_id("WRECKSHOP_LIVE_RUN_ID")?,original_id("WRECKSHOP_LIVE_SESSION_ID")?,original_id("WRECKSHOP_LIVE_PROCESS_ID")?];
    let capture=[original_id("WRECKSHOP_CAPTURE_RUN_ID")?,original_id("WRECKSHOP_CAPTURE_SESSION_ID")?,original_id("WRECKSHOP_CAPTURE_PROCESS_ID")?];
    bind_delivery(d,std::process::id(),(u64::from(created.high)<<32)|u64::from(created.low),owner,live,capture).map(Some)
}
#[cfg(test)]
mod delivery_tests {
    use super::*;
    fn delivery()->protocol::Delivery {
        protocol::Delivery{nomination:protocol::Nomination{run:31,role:protocol::Role::A},
            pid:7,created:8,supervisor:9,native_capture:"a".repeat(32)}
    }
    include!("cases/steady_initial_start/actual_child_birth_owner_and_capture_are_required.rs");
}