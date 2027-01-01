//! Shared by the Host supervisor and the worker's own measurement command.
//! A Windows job that bounds one worker's memory, refuses it child processes and
//! ends it with the Host.
//! The job is closed only when its last handle closes, so a Host that crashes
//! cannot leave the worker running.

use std::{
    io,
    os::windows::io::{AsRawHandle, FromRawHandle, OwnedHandle, RawHandle},
    process::Child,
    ptr,
};

/// Committed memory allowed for one worker process, including compilation.
pub(super) const WORKER_MEMORY: usize = 512 * 1024 * 1024;
/// Starts a worker without a console. A console host would count as a second
/// process in the job.
pub(super) const DETACHED_PROCESS: u32 = 0x0000_0008;

const BASIC_ACCOUNTING_INFORMATION: i32 = 1;
const EXTENDED_LIMIT_INFORMATION: i32 = 9;
const LIMIT_ACTIVE_PROCESS: u32 = 0x0008;
const LIMIT_PROCESS_MEMORY: u32 = 0x0100;
const LIMIT_KILL_ON_JOB_CLOSE: u32 = 0x2000;

/// `JOBOBJECT_BASIC_LIMIT_INFORMATION`.
#[repr(C)]
#[derive(Default)]
struct BasicLimits {
    process_user_time: i64,
    job_user_time: i64,
    flags: u32,
    minimum_working_set: usize,
    maximum_working_set: usize,
    active_processes: u32,
    affinity: usize,
    priority_class: u32,
    scheduling_class: u32,
}

/// `JOBOBJECT_EXTENDED_LIMIT_INFORMATION`.
#[repr(C)]
#[derive(Default)]
struct ExtendedLimits {
    basic: BasicLimits,
    io_counters: [u64; 6],
    process_memory: usize,
    job_memory: usize,
    peak_process_memory: usize,
    peak_job_memory: usize,
}

/// `JOBOBJECT_BASIC_ACCOUNTING_INFORMATION`.
#[repr(C)]
#[derive(Default)]
struct Accounting {
    times: [i64; 4],
    page_faults: u32,
    total_processes: u32,
    active_processes: u32,
    terminated_processes: u32,
}

#[cfg(target_pointer_width = "64")]
const _: () = assert!(size_of::<BasicLimits>() == 64 && size_of::<ExtendedLimits>() == 144);
const _: () = assert!(size_of::<Accounting>() == 48);

#[link(name = "kernel32")]
unsafe extern "system" {
    fn CreateJobObjectW(attributes: *const u8, name: *const u16) -> RawHandle;
    fn SetInformationJobObject(
        job: RawHandle,
        class: i32,
        information: *const ExtendedLimits,
        length: u32,
    ) -> i32;
    fn QueryInformationJobObject(
        job: RawHandle,
        class: i32,
        information: *mut u8,
        length: u32,
        returned: *mut u32,
    ) -> i32;
    fn AssignProcessToJobObject(job: RawHandle, process: RawHandle) -> i32;
}

/// Dropping this closes the only handle, which ends the child if it still runs.
pub(super) struct Job {
    handle: OwnedHandle,
}

impl Job {
    /// `memory` bounds the bytes that the child can commit. The child must have no
    /// console, because its console host could count as a second process.
    pub(super) fn confine(child: &Child, memory: usize) -> io::Result<Self> {
        // SAFETY: Both pointers may be null. That gives an unnamed job whose
        // handle is not inherited.
        let handle = unsafe { CreateJobObjectW(ptr::null(), ptr::null()) };
        if handle.is_null() {
            return Err(io::Error::last_os_error());
        }
        // SAFETY: The call above returned this handle and nothing else owns it.
        let handle = unsafe { OwnedHandle::from_raw_handle(handle) };
        let limits = ExtendedLimits {
            basic: BasicLimits {
                flags: LIMIT_ACTIVE_PROCESS | LIMIT_PROCESS_MEMORY | LIMIT_KILL_ON_JOB_CLOSE,
                active_processes: 1,
                ..BasicLimits::default()
            },
            process_memory: memory,
            ..ExtendedLimits::default()
        };
        // SAFETY: The job handle is open, and the pointer and length describe
        // one initialized structure of the requested class.
        let limited = unsafe {
            SetInformationJobObject(
                handle.as_raw_handle(),
                EXTENDED_LIMIT_INFORMATION,
                &limits,
                size_of::<ExtendedLimits>() as u32,
            )
        };
        if limited == 0 {
            return Err(io::Error::last_os_error());
        }
        // SAFETY: Both handles stay open for the call. The child is borrowed.
        let assigned =
            unsafe { AssignProcessToJobObject(handle.as_raw_handle(), child.as_raw_handle()) };
        if assigned == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(Self { handle })
    }

    /// The most memory in bytes that the child had committed, even if it has
    /// already exited.
    #[allow(dead_code)] // Only `--measure-addon` reads it.
    pub(super) fn peak_memory(&self) -> io::Result<usize> {
        let mut limits = ExtendedLimits::default();
        // SAFETY: The structure is the one this class fills.
        unsafe { self.query(EXTENDED_LIMIT_INFORMATION, &mut limits)? };
        Ok(limits.peak_process_memory)
    }

    /// How many processes the job has ever held, including any that exited.
    #[allow(dead_code)] // Only `--measure-addon` reads it.
    pub(super) fn processes(&self) -> io::Result<u32> {
        let mut accounting = Accounting::default();
        // SAFETY: The structure is the one this class fills.
        unsafe { self.query(BASIC_ACCOUNTING_INFORMATION, &mut accounting)? };
        Ok(accounting.total_processes)
    }

    /// # Safety
    /// `T` must be the structure that Windows defines for `class`, and every
    /// bit pattern must be valid for it.
    unsafe fn query<T>(&self, class: i32, information: &mut T) -> io::Result<()> {
        // SAFETY: The job handle is open, and the pointer and length describe
        // one writable structure, which the caller matched to the class. The
        // last pointer may be null.
        let queried = unsafe {
            QueryInformationJobObject(
                self.handle.as_raw_handle(),
                class,
                ptr::from_mut(information).cast(),
                size_of::<T>() as u32,
                ptr::null_mut(),
            )
        };
        if queried == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(())
    }
}
