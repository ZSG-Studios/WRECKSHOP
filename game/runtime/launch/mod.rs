#[cfg(all(windows, debug_assertions, feature = "client", not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
pub(crate) mod steady_initial_start;

#[cfg(all(windows, debug_assertions, feature = "client", not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
mod selected_start_projection {
    use crate::client::initial_window::MeasuredPrimaryWorkArea;

    const WIDTH: u32 = 1280;
    const HEIGHT: u32 = 720;

    const MONITOR_DEFAULT_TO_NULL: u32 = 0;
    const MONITOR_INFO_PRIMARY: u32 = 1;
    const CURRENT_SETTINGS: i32 = -1;
    const MODE_EXTENT_AND_REFRESH: u32 = 0x0058_0000;
    const STOCK_STYLE: u32 = 0x00cf_0000 | 0x0400_0000 | 0x0200_0000;
    const STOCK_EX_STYLE: u32 = 0x0000_0100 | 0x0000_0010 | 0x0004_0000;

    #[repr(C)]
    struct Point { x: i32, y: i32 }

    #[repr(C)]
    #[derive(Clone, Copy, Default)]
    struct Rect {
        left: i32,
        top: i32,
        right: i32,
        bottom: i32,
    }

    #[repr(C)]
    struct MonitorInfo { size: u32, monitor: Rect, work: Rect, flags: u32 }

    // DEVMODEW's standard fixed 220-byte Windows layout, with no driver tail.
    #[repr(C, align(4))]
    struct DisplayMode { bytes: [u8; 220] }
    impl DisplayMode {
        fn current() -> Self {
            let mut mode = Self { bytes: [0; 220] };
            mode.bytes[68..70].copy_from_slice(&220_u16.to_ne_bytes());
            mode
        }

        fn field(&self, offset: usize) -> u32 {
            u32::from_ne_bytes(self.bytes[offset..offset + 4].try_into().expect("fixed DEVMODEW field"))
        }
    }

    fn mode_matches_primary(mode: &DisplayMode, monitor: Rect) -> bool {
        let width = mode.field(172);
        let height = mode.field(176);
        mode.field(72) & MODE_EXTENT_AND_REFRESH == MODE_EXTENT_AND_REFRESH
            && width > 0 && height > 0 && mode.field(184) == 144
            && i64::from(width) == i64::from(monitor.right) - i64::from(monitor.left)
            && i64::from(height) == i64::from(monitor.bottom) - i64::from(monitor.top)
    }

    #[link(name = "user32")]
    unsafe extern "system" {
        fn MonitorFromPoint(point: Point, flags: u32) -> isize;
        fn GetMonitorInfoW(monitor: isize, info: *mut MonitorInfo) -> i32;
        fn EnumDisplaySettingsW(device: *const u16, mode: i32, settings: *mut DisplayMode) -> i32;
        fn GetDpiForSystem() -> u32;
        fn AdjustWindowRectExForDpi(rect: *mut Rect, style: u32, menu: i32, ex_style: u32, dpi: u32) -> i32;
    }

    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn LoadLibraryExW(name: *const u16, file: isize, flags: u32) -> isize;
        fn GetProcAddress(module: isize, name: *const u8) -> *const std::ffi::c_void;
        fn FreeLibrary(module: isize) -> i32;
    }

    fn primary_scale(monitor: isize) -> Result<i32, &'static str> {
        const LOAD_LIBRARY_SEARCH_SYSTEM32: u32 = 0x0000_0800;
        const SHCORE: [u16; 11] = [
            b's' as u16, b'h' as u16, b'c' as u16, b'o' as u16, b'r' as u16,
            b'e' as u16, b'.' as u16, b'd' as u16, b'l' as u16, b'l' as u16, 0,
        ];
        // The pinned linker sysroot has no shcore import archive. Resolve only
        // this documented export of the Windows system DLL, held through the call.
        let library = unsafe { LoadLibraryExW(SHCORE.as_ptr(), 0, LOAD_LIBRARY_SEARCH_SYSTEM32) };
        if library == 0 {
            return Err("System monitor scale API is unavailable");
        }
        let symbol = unsafe { GetProcAddress(library, b"GetScaleFactorForMonitor\0".as_ptr()) };
        let mut scale = 0;
        let status = if symbol.is_null() {
            None
        } else {
            // SAFETY: this is the named system export with the documented ABI.
            let get_scale = unsafe {
                std::mem::transmute::<*const std::ffi::c_void, unsafe extern "system" fn(isize, *mut i32) -> i32>(symbol)
            };
            Some(unsafe { get_scale(monitor, &mut scale) })
        };
        let released = unsafe { FreeLibrary(library) };
        if status != Some(0) || released == 0 {
            return Err("Primary monitor scale is unavailable");
        }
        Ok(scale)
    }

    // Read-only source for the already-selected startup owner. Its output is
    // local evidence, not permission or proof of the peer's projection.
    pub(super) fn measure_selected_primary_projection() -> Result<MeasuredPrimaryWorkArea, &'static str> {
        // Windows virtual-screen origin belongs to the primary. Verify its flag,
        // and allow neither a nearest-monitor fallback nor monitor enumeration.
        let monitor = unsafe { MonitorFromPoint(Point { x: 0, y: 0 }, MONITOR_DEFAULT_TO_NULL) };
        let mut info = MonitorInfo {
            size: std::mem::size_of::<MonitorInfo>() as u32,
            monitor: Rect::default(),
            work: Rect::default(),
            flags: 0,
        };
        if monitor == 0 || unsafe { GetMonitorInfoW(monitor, &mut info) } == 0 {
            return Err("Primary monitor work area is unavailable");
        }
        if info.flags & MONITOR_INFO_PRIMARY == 0 {
            return Err("Virtual origin did not identify the primary monitor");
        }
        // Before Winit establishes DPI awareness, qualify the work coordinate basis
        // against the nonvirtualized current primary device mode. Do not set DPI.
        let mut mode = DisplayMode::current();
        if unsafe { EnumDisplaySettingsW(std::ptr::null(), CURRENT_SETTINGS, &mut mode) } == 0 ||
            !mode_matches_primary(&mode, info.monitor)
        {
            return Err("Current primary physical mode or work-area coordinate basis differs");
        }
        let dpi = unsafe { GetDpiForSystem() };
        if dpi != 96 || primary_scale(monitor)? != 100 {
            return Err("Primary monitor has no verified 96-DPI unit-scale projection");
        }
        let mut frame = Rect { left: 0, top: 0, right: WIDTH as i32, bottom: HEIGHT as i32 };
        // Winit 0.30.13's ordinary resizable top-level window has no native menu.
        // Min/max buttons, clip flags, taskbar and edge flags follow Bevy defaults.
        if unsafe { AdjustWindowRectExForDpi(&mut frame, STOCK_STYLE, 0, STOCK_EX_STYLE, dpi) } == 0 {
            return Err("Stock decorated Windowed frame metrics are unavailable");
        }
        projection_from_metrics(info.work, info.monitor, frame, dpi)
    }

    #[cfg(test)]
    mod tests {
        use super::*;
        include!("cases/steady_initial_projection_refuses_nonphysical_or_wrong_refresh.rs");
    }

    fn projection_from_metrics(
        work: Rect,
        monitor: Rect,
        frame: Rect,
        dpi: u32,
    ) -> Result<MeasuredPrimaryWorkArea, &'static str> {
        if work.left < monitor.left || work.top < monitor.top || work.right > monitor.right
            || work.bottom > monitor.bottom || work.left >= work.right || work.top >= work.bottom
        {
            return Err("Invalid physical primary work area");
        }
        let width = i64::from(frame.right) - i64::from(frame.left);
        let height = i64::from(frame.bottom) - i64::from(frame.top);
        let decorated_outer_width = u32::try_from(width).map_err(|_| "Invalid stock frame width")?;
        let decorated_outer_height = u32::try_from(height).map_err(|_| "Invalid stock frame height")?;
        if dpi != 96 || decorated_outer_width < WIDTH || decorated_outer_height < HEIGHT {
            return Err("Invalid stock window frame or DPI projection");
        }
        Ok(MeasuredPrimaryWorkArea {
            left: work.left, top: work.top, right: work.right, bottom: work.bottom,
            dpi, decorated_outer_width, decorated_outer_height,
        })
    }
}

#[cfg(all(windows, debug_assertions, feature = "client", not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
fn selected_initial_window(
    original: &steady_initial_start::OriginalStart,
    measure: impl FnOnce() -> Result<crate::client::initial_window::MeasuredPrimaryWorkArea, String>,
) -> Result<crate::client::initial_window::InitialWindow, String> {
    use crate::client::initial_window::{InitialWindow, SteadyRole};

    let work = measure()?;
    let role = match original.role {
        steady_initial_start::Role::A => SteadyRole::A,
        steady_initial_start::Role::B => SteadyRole::B,
    };
    Ok(InitialWindow { run: original.run, session: original.session, capture: original.capture,
        role, attempt: original.attempt, pid: original.pid, work })
}

#[cfg(all(windows, debug_assertions, feature = "client", not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
pub(crate) fn run_selected_steady_initial(
    config: ClientConfig,
    selected: steady_initial_start::SelectedOriginal,
) -> Result<(), String> {
    let placement = selected_initial_window(&selected.original, || {
        selected_start_projection::measure_selected_primary_projection().map_err(|error| error.to_string())
    })?;
    steady_initial_start::run(config, Some(selected.request), &selected.original, Some(placement))
}

#[cfg(all(test, windows, debug_assertions, feature = "client", not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
mod steady_initial_dispatch_tests {
    use super::*;
    include!("cases/steady_initial_dispatch_keeps_selected_role_and_measured_work.rs");
    include!("cases/steady_initial_dispatch_propagates_projection_refusal.rs");
}

#[cfg(all(windows, feature = "server"))]
pub(crate) mod requested_profiles;
#[cfg(all(windows, debug_assertions))]
pub(crate) mod h11_startup;
#[cfg(all(windows, debug_assertions))]
pub(crate) mod contact_denial_startup;
#[cfg(all(windows, debug_assertions, feature = "server"))]
mod fixture_io_owner;
#[cfg(all(windows, debug_assertions, any(feature = "server", feature = "gameplay-trial")))]
mod fixture_owned;
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(crate) mod gameplay;
#[cfg(all(windows, debug_assertions, feature = "gameplay-trial"))]
pub(crate) mod gameplay_entry;
#[cfg(all(windows, debug_assertions, feature = "server"))]
pub(crate) mod ordinary_full_fixture;
#[cfg(all(windows, debug_assertions, feature = "server"))]
pub(crate) mod ordinary_full_startup;

// Selection validation is present on unsupported roles/builds so supplied data cannot fall through.
pub(crate) mod protocol_deadline_startup;

use std::{
    ffi::{OsStr, OsString},
    path::PathBuf,
};

#[cfg(any(feature = "client", feature = "server"))]
use std::net::SocketAddr;

const COMMON_USAGE: &str = "usage: wreckshop [--catalog [experience-id | addon-id] | --startup <packages> <experience-id>]";
const CATALOG_USAGE: &str = "usage: wreckshop --catalog [experience-id | addon-id]";
const STARTUP_USAGE: &str = "usage: wreckshop --startup <packages> <experience-id>";
#[cfg(feature = "server")]
const HOST_USAGE: &str = "usage: wreckshop --host <experience> <bind> <session-dir>";
#[cfg(all(windows, feature = "server"))]
const HOST_PROFILES_USAGE: &str = "usage: wreckshop --host <experience> <bind> <session-dir> --requested-profiles <path>";
#[cfg(feature = "server")]
const PROVISION_USAGE: &str = "usage: wreckshop --provision <request-file>";
#[cfg(feature = "client")]
const JOIN_USAGE: &str =
    "usage: wreckshop --join <experience> <server> <connection-file> [--script <path>]";

#[cfg(feature = "server")]
pub(crate) struct ServerConfig {
    pub(crate) experience: String,
    pub(crate) bind: SocketAddr,
    pub(crate) session_dir: PathBuf,
}

#[cfg(feature = "client")]
pub(crate) struct ClientConfig {
    pub(crate) experience: String,
    pub(crate) server: SocketAddr,
    pub(crate) connection_file: PathBuf,
    pub(crate) script: Option<PathBuf>,
}

/// Parse the full command before initializing any role services.
pub(crate) enum Launch {
    #[cfg(feature = "client")]
    Local,
    Catalog(Option<String>),
    Startup {
        packages: PathBuf,
        experience: String,
    },
    #[cfg(feature = "server")]
    Host(ServerConfig),
    #[cfg(all(windows, feature = "server"))]
    HostWithProfiles { config: ServerConfig, profiles_file: PathBuf },
    #[cfg(feature = "server")]
    Provision(PathBuf),
    #[cfg(feature = "client")]
    Join(ClientConfig),
}

impl Launch {
    pub(crate) fn parse(args: &[OsString]) -> Result<Self, String> {
        let Some((flag, rest)) = args.split_first() else {
            #[cfg(feature = "client")]
            return Ok(Self::Local);
            #[cfg(not(feature = "client"))]
            return Err(usage());
        };
        match (flag.to_str(), rest) {
            (Some("--catalog"), []) => Ok(Self::Catalog(None)),
            (Some("--catalog"), [id]) => Ok(Self::Catalog(Some(operand_id(id, CATALOG_USAGE)?))),
            (Some("--catalog"), _) => Err(CATALOG_USAGE.into()),
            (Some("--startup"), [packages, experience]) => Ok(Self::Startup {
                packages: operand_path(packages, STARTUP_USAGE)?,
                experience: operand_id(experience, STARTUP_USAGE)?,
            }),
            (Some("--startup"), _) => Err(STARTUP_USAGE.into()),
            #[cfg(all(windows, feature = "server"))]
            (Some("--host"), [experience, bind, session_dir, option, profiles_file])
                if option == "--requested-profiles" => {
                let (experience, bind, session_dir) =
                    role_operands(experience, bind, session_dir, HOST_PROFILES_USAGE)?;
                Ok(Self::HostWithProfiles {
                    config: ServerConfig { experience, bind, session_dir },
                    profiles_file: operand_path(profiles_file, HOST_PROFILES_USAGE)?,
                })
            }
            #[cfg(feature = "server")]
            (Some("--host"), [experience, bind, session_dir]) => {
                let (experience, bind, session_dir) =
                    role_operands(experience, bind, session_dir, HOST_USAGE)?;
                Ok(Self::Host(ServerConfig {
                    experience,
                    bind,
                    session_dir,
                }))
            }
            #[cfg(feature = "server")]
            (Some("--host"), _) => Err(HOST_USAGE.into()),
            #[cfg(feature = "server")]
            (Some("--provision"), [request_file]) => {
                operand_path(request_file, PROVISION_USAGE).map(Self::Provision)
            }
            #[cfg(feature = "server")]
            (Some("--provision"), _) => Err(PROVISION_USAGE.into()),
            #[cfg(feature = "client")]
            (Some("--join"), [experience, server, connection_file, tail @ ..]) => {
                let script = match tail {
                    [] => None,
                    [flag, path] if flag == "--script" => Some(operand_path(path, JOIN_USAGE)?),
                    _ => return Err(JOIN_USAGE.into()),
                };
                let (experience, server, connection_file) =
                    role_operands(experience, server, connection_file, JOIN_USAGE)?;
                Ok(Self::Join(ClientConfig {
                    experience,
                    server,
                    connection_file,
                    script,
                }))
            }
            #[cfg(feature = "client")]
            (Some("--join"), _) => Err(JOIN_USAGE.into()),
            _ => Err(usage()),
        }
    }
}

fn usage() -> String {
    [
        COMMON_USAGE,
        #[cfg(feature = "client")]
        JOIN_USAGE,
        #[cfg(feature = "server")]
        HOST_USAGE,
        #[cfg(feature = "server")]
        PROVISION_USAGE,
    ]
    .join("\n")
}

#[cfg(any(feature = "server", feature = "client"))]
fn role_operands(
    experience: &OsStr,
    address: &OsStr,
    path: &OsStr,
    usage: &str,
) -> Result<(String, SocketAddr, PathBuf), String> {
    let experience = operand_id(experience, usage)?;
    let address = address
        .to_str()
        .and_then(|address| address.parse().ok())
        .ok_or_else(|| usage.to_owned())?;
    Ok((experience, address, operand_path(path, usage)?))
}

fn operand_id(id: &OsStr, usage: &str) -> Result<String, String> {
    id.to_str()
        .filter(|id| !id.is_empty() && !id.starts_with('-'))
        .map(str::to_owned)
        .ok_or_else(|| usage.to_owned())
}

fn operand_path(path: &OsStr, usage: &str) -> Result<PathBuf, String> {
    if path.is_empty() || path.as_encoded_bytes().starts_with(b"-") {
        return Err(usage.to_owned());
    }
    Ok(path.into())
}
