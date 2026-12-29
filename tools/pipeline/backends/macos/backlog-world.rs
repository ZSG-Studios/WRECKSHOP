// Restrict the loader transcript to the launched process. The GUI check
// uses owner PIDs only. Never record other applications' window details.
include!("../../domains/backlog/world_observer.rs");

mod host {
    use std::{fs, io, os::unix::process::CommandExt, path::Path, process::{Child, Command}};
    pub type Guard = ();
    pub fn guard() -> io::Result<Guard> { Ok(()) }

    unsafe extern "C" {
        fn killpg(group: i32, signal: i32) -> i32;
        fn alarm(seconds: u32) -> u32;
    }
    pub fn stop(child: &mut Child) -> io::Result<()> {
        let id = i32::try_from(child.id()).map_err(io::Error::other)?;
        if id < 2 { return Err(io::Error::other("missing private group")); }
        if unsafe { killpg(id, 9) } != 0 { return Err(io::Error::last_os_error()); }
        Ok(())
    }

    use std::{ffi::c_void, mem::size_of_val};
    type Ref = *const c_void;

    #[link(name = "proc")]
    unsafe extern "C" {
        fn proc_listchildpids(parent: i32, buffer: *mut c_void, size: i32) -> i32;
        fn proc_pidpath(pid: i32, buffer: *mut c_void, size: u32) -> i32;
    }

    #[link(name = "CoreGraphics", kind = "framework")]
    unsafe extern "C" {
        fn CGWindowListCopyWindowInfo(option: u32, relative: u32) -> Ref;
        static kCGWindowOwnerPID: Ref;
    }
    #[link(name = "CoreFoundation", kind = "framework")]
    unsafe extern "C" {
        fn CFRelease(value: Ref);
        fn CFArrayGetCount(array: Ref) -> isize;
        fn CFArrayGetValueAtIndex(array: Ref, index: isize) -> Ref;
        fn CFDictionaryGetValue(dictionary: Ref, key: Ref) -> Ref;
        fn CFNumberGetValue(number: Ref, kind: isize, output: *mut i32) -> u8;
    }

    pub fn configure(cmd: &mut Command, inspect: bool) {
        // The probe retains its own deadline across exec, even if its
        // supervisor stalls. The normal 30s ready and 5s stop limits win.
        unsafe {
            cmd.pre_exec(|| {
                alarm(40);
                Ok(())
            });
        }
        cmd.process_group(0);
        if inspect { cmd.env("DYLD_PRINT_LIBRARIES", "1"); }
    }

    pub fn observe(child: &Child, _: &Guard, stderr: &Path) -> io::Result<()> {
        let id = i32::try_from(child.id()).map_err(io::Error::other)?;
        let mut image = [0u8; 4096];
        let len = unsafe { proc_pidpath(id, image.as_mut_ptr().cast(), image.len() as u32) };
        if len <= 0 || len as usize >= image.len() { return Err(io::Error::last_os_error()); }
        let name = std::str::from_utf8(&image[..len as usize]).map_err(io::Error::other)?;
        println!("module {}", name.trim_end_matches('\0'));
        let prefix = format!("dyld[{id}]:");
        for line in fs::read_to_string(stderr)?.lines() {
            if let Some(record) = line.strip_prefix(&prefix) {
                let start = record.find('/').ok_or_else(|| io::Error::other("unreadable dyld record"))?;
                println!("module {}", &record[start..]);
            }
        }
        let mut ids = [0i32; 256];
        let children = unsafe { proc_listchildpids(id, ids.as_mut_ptr().cast(), size_of_val(&ids) as i32) };
        if children < 0 { return Err(io::Error::last_os_error()); }
        println!("children {children}");
        if children != 0 { return Err(io::Error::other("probe started children")); }
        let mut window = false;
        unsafe {
            let list = CGWindowListCopyWindowInfo(1, 0);
            if list.is_null() { return Err(io::Error::other("window census unavailable")); }
            for index in 0..CFArrayGetCount(list) {
                let mut owner = 0;
                let pid = CFDictionaryGetValue(CFArrayGetValueAtIndex(list, index), kCGWindowOwnerPID);
                if pid.is_null() || CFNumberGetValue(pid, 3, &mut owner) == 0 {
                    CFRelease(list);
                    return Err(io::Error::other("missing window owner"));
                }
                if owner == id { window = true; }
            }
            CFRelease(list);
        }
        println!("window {window}");
        Ok(())
    }
}
