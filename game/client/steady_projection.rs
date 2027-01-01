//! Native projection for the admitted Windows Steady client.
//!
//! Read on the client owner thread after ordinary Winit setup, before native
//! primary creation. The result must match the independently approved tuple.

use super::initial_window::MeasuredPrimaryWorkArea;

pub(super) const WIDTH: u32 = 1280;
pub(super) const HEIGHT: u32 = 720;

const MONITOR_DEFAULT_TO_NULL: u32 = 0;
const MONITOR_INFO_PRIMARY: u32 = 1;
const PER_MONITOR_AWARE_V2: isize = -4;
const STOCK_STYLE: u32 = 0x00cf_0000 | 0x0400_0000 | 0x0200_0000;
const STOCK_EX_STYLE: u32 = 0x0000_0100 | 0x0000_0010 | 0x0004_0000;

#[repr(C)]
struct Point { x: i32, y: i32 }

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub(super) struct Rect {
    pub(super) left: i32,
    pub(super) top: i32,
    pub(super) right: i32,
    pub(super) bottom: i32,
}

#[repr(C)]
struct MonitorInfo { size: u32, monitor: Rect, work: Rect, flags: u32 }

#[link(name = "user32")]
unsafe extern "system" {
    fn MonitorFromPoint(point: Point, flags: u32) -> isize;
    fn GetMonitorInfoW(monitor: isize, info: *mut MonitorInfo) -> i32;
    fn GetThreadDpiAwarenessContext() -> isize;
    fn AreDpiAwarenessContextsEqual(first: isize, second: isize) -> i32;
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
pub(crate) fn measure_selected_primary_projection() -> Result<MeasuredPrimaryWorkArea, &'static str> {
    // No DPI-context setter. The ordinary Winit event loop initializes it.
    if unsafe { AreDpiAwarenessContextsEqual(GetThreadDpiAwarenessContext(), PER_MONITOR_AWARE_V2) } == 0 {
        return Err("Normal per-monitor-v2 Client DPI context is unavailable");
    }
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

pub(super) fn projection_from_metrics(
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
