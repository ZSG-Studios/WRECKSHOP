// Only the child launched by the supervisor and its private job are observed.
include!("../../domains/backlog/world_observer.rs");

mod host {
    use std::{ffi::c_void, io, mem::{size_of, size_of_val}, os::windows::{io::{AsRawHandle, FromRawHandle, OwnedHandle},
        process::CommandExt}, path::Path, process::{Child, Command}, ptr::null_mut};

    type Handle = *mut c_void;
    // The supervisor joins before spawn, so even early descendants are in
    // the same job. Let the OS close this last handle when the supervisor
    // exits, so kill-on-close cannot terminate it before it flushes evidence.
    pub type Guard = std::mem::ManuallyDrop<OwnedHandle>;
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetCurrentProcess() -> Handle;
        fn OpenProcess(access: u32, inherit: i32, pid: u32) -> Handle;
        fn IsProcessInJob(process: Handle, job: Handle, answer: *mut i32) -> i32;
        fn QueryFullProcessImageNameW(process: Handle, flags: u32, path: *mut u16, len: *mut u32) -> i32;
        fn CreateJobObjectW(attrs: Handle, name: *const u16) -> Handle;
        fn SetInformationJobObject(job: Handle, kind: i32, data: Handle, bytes: u32) -> i32;
        fn AssignProcessToJobObject(job: Handle, process: Handle) -> i32;
        fn QueryInformationJobObject(job: Handle, kind: i32, data: Handle, bytes: u32, used: *mut u32) -> i32;
        fn K32EnumProcessModules(process: Handle, modules: *mut Handle, bytes: u32, needed: *mut u32) -> i32;
        fn K32GetModuleFileNameExW(process: Handle, module: Handle, path: *mut u16, len: u32) -> u32;
    }
    #[link(name = "user32")]
    unsafe extern "system" {
        fn EnumWindows(callback: unsafe extern "system" fn(Handle, isize) -> i32, context: isize) -> i32;
        fn GetWindowThreadProcessId(window: Handle, pid: *mut u32) -> u32;
        fn IsWindowVisible(window: Handle) -> i32;
    }

    fn check(status: i32) -> io::Result<()> {
        if status == 0 { return Err(io::Error::last_os_error()); }
        Ok(())
    }

    pub fn configure(cmd: &mut Command, _: bool) { cmd.creation_flags(0x08000000); }

    pub fn guard() -> io::Result<Guard> {
        // Windows x64 JOBOBJECT_EXTENDED_LIMIT_INFORMATION, LimitFlags at byte 16.
        let mut limits = [0u64; 18];
        limits[2] = 0x2000; // kill this job's members on handle close
        unsafe {
            let handle = CreateJobObjectW(null_mut(), std::ptr::null());
            if handle.is_null() { return Err(io::Error::last_os_error()); }
            let job = OwnedHandle::from_raw_handle(handle);
            check(SetInformationJobObject(handle, 9, limits.as_mut_ptr().cast(), 144))?;
            check(AssignProcessToJobObject(handle, GetCurrentProcess()))?;
            Ok(std::mem::ManuallyDrop::new(job))
        }
    }

    pub fn stop(child: &mut Child) -> io::Result<()> { child.kill() }

    unsafe extern "system" fn window(hwnd: Handle, context: isize) -> i32 {
        let observed = unsafe { &mut *(context as *mut (u32, bool)) };
        let mut pid = 0;
        unsafe {
            GetWindowThreadProcessId(hwnd, &mut pid);
            if pid == observed.0 && IsWindowVisible(hwnd) != 0 { observed.1 = true; }
        }
        1
    }

    // CREATE_NO_WINDOW can create a private console host. Only exclude
    // the system image of a confirmed member of this specific job.
    fn console_host(job: &Guard, pid: u32) -> io::Result<bool> {
        let mut path = vec![0u16; 32768];
        let mut len = path.len() as u32;
        unsafe {
            let raw = OpenProcess(0x1000, 0, pid); // PROCESS_QUERY_LIMITED_INFORMATION
            if raw.is_null() { return Err(io::Error::last_os_error()); }
            let process = OwnedHandle::from_raw_handle(raw);
            let mut member = 0;
            check(IsProcessInJob(process.as_raw_handle(), job.as_raw_handle(), &mut member))?;
            if member == 0 { return Err(io::Error::other("job membership changed")); }
            check(QueryFullProcessImageNameW(raw, 0, path.as_mut_ptr(), &mut len))?;
        }
        let root = std::env::var("SystemRoot").map_err(io::Error::other)?;
        let name = String::from_utf16(&path[..len as usize]).map_err(io::Error::other)?;
        Ok(name.eq_ignore_ascii_case(&format!(r"{root}\System32\conhost.exe")))
    }

    pub fn observe(child: &Child, job: &Guard, _: &Path) -> io::Result<()> {
        let handle = child.as_raw_handle();
        let mut modules = [null_mut(); 1024];
        let capacity = size_of_val(&modules) as u32;
        let mut bytes = 0;
        unsafe { check(K32EnumProcessModules(handle, modules.as_mut_ptr(), capacity, &mut bytes))?; }
        if bytes == 0 || bytes > capacity || bytes as usize % size_of::<Handle>() != 0 {
            return Err(io::Error::other("incomplete probe module snapshot"));
        }
        for module in &modules[..bytes as usize / size_of::<Handle>()] {
            let mut buffer = vec![0u16; 32768];
            let len = unsafe { K32GetModuleFileNameExW(handle, *module, buffer.as_mut_ptr(), buffer.len() as u32) };
            if len == 0 || len as usize >= buffer.len() { return Err(io::Error::other("unreadable module")); }
            let name = String::from_utf16(&buffer[..len as usize]).map_err(io::Error::other)?;
            println!("module {name}");
        }
        let mut owner = (child.id(), false);
        let mut ids = [0usize; 64];
        unsafe {
            check(EnumWindows(window, (&mut owner as *mut (u32, bool)) as isize))?;
            check(QueryInformationJobObject(job.as_raw_handle(), 3, ids.as_mut_ptr().cast(),
                  size_of_val(&ids) as u32, null_mut()))?;
        }
        let count = ids[0] >> 32;
        if count < 2 || count >= ids.len() || count != (ids[0] & 0xffffffff) ||
           !ids[1..=count].contains(&(std::process::id() as usize)) ||
           !ids[1..=count].contains(&(child.id() as usize)) {
            return Err(io::Error::other("incomplete job snapshot"));
        }
        let mut children = 0;
        for &pid in &ids[1..=count] {
            let pid = u32::try_from(pid).map_err(io::Error::other)?;
            if pid != child.id() && pid != std::process::id() && !console_host(job, pid)? {
                children += 1;
            }
        }
        println!("children {children}");
        println!("window {}", owner.1);
        Ok(())
    }
}
