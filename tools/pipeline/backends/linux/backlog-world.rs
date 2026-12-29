// A headless Linux child must have no display socket, including inherited
// descriptors. Check every worker's children, not just the main thread's.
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

    pub fn configure(cmd: &mut Command, _: bool) {
        // The probe retains its own deadline across exec, even if its
        // supervisor stalls. The normal 30s ready and 5s stop limits win.
        unsafe {
            cmd.pre_exec(|| {
                alarm(40);
                Ok(())
            });
        }
        cmd.process_group(0).env_remove("DISPLAY").env_remove("WAYLAND_DISPLAY");
    }

    pub fn observe(child: &Child, _: &Guard, _: &Path) -> io::Result<()> {
        let root = std::path::PathBuf::from(format!("/proc/{}", child.id()));
        let mut images = std::collections::BTreeSet::new();
        for line in fs::read_to_string(root.join("maps"))?.lines() {
            let flags = line.split_whitespace().nth(1).ok_or_else(|| io::Error::other("missing map flags"))?;
            if !flags.contains('x') { continue; }
            if let Some(start) = line.find('/') { images.insert(line[start..].to_owned()); }
        }
        for module in images { println!("module {module}"); }
        let mut children = 0;
        for task in fs::read_dir(root.join("task"))? {
            children += fs::read_to_string(task?.path().join("children"))?.split_whitespace().count();
        }
        let mut socket = false;
        for descriptor in fs::read_dir(root.join("fd"))? {
            let target = fs::read_link(descriptor?.path())?;
            if target.to_string_lossy().starts_with("socket:") { socket = true; }
        }
        println!("children {children}");
        if children != 0 { return Err(io::Error::other("probe started children")); }
        println!("display_socket {socket}");
        Ok(())
    }
}
