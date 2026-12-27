//! Minimal Preview 1 imports for the fixture runtimes. There are no inherited
//! descriptors, directories, environment variables, network services or clocks.
use super::{Guest, Profile};
use wasmtime::{Caller, Linker, Result, bail, format_err};

const WASI: &str = "wasi_snapshot_preview1";
const BADF: u32 = 8;
const NOSYS: u32 = 52;

fn write(caller: &mut Caller<'_, Guest>, address: u32, data: &[u8]) -> Result<()> {
    let memory = caller
        .get_export("memory")
        .and_then(|export| export.into_memory())
        .ok_or_else(|| format_err!("missing guest memory"))?;
    memory.write(caller, address as usize, data)?;
    Ok(())
}

pub(super) fn attach(linker: &mut Linker<Guest>, profile: Profile) -> Result<()> {
    if profile == Profile::Direct {
        return Ok(());
    }

    linker.func_wrap(
        WASI,
        "clock_time_get",
        |mut caller: Caller<'_, Guest>, id: u32, _: u64, dest: u32| -> Result<u32> {
            if id > 3 {
                return Ok(28);
            }
            let stamp = caller.data().clock.saturating_add(1000);
            caller.data_mut().clock = stamp;
            write(&mut caller, dest, &stamp.to_le_bytes())?;
            Ok(0)
        },
    )?;
    linker.func_wrap(WASI, "fd_close", |_: u32| BADF)?;
    linker.func_wrap(WASI, "fd_seek", |_: u32, _: u64, _: u32, _: u32| BADF)?;
    linker.func_wrap(WASI, "fd_write", |_: u32, _: u32, _: u32, _: u32| BADF)?;
    if profile == Profile::QuickJs {
        return Ok(());
    }

    linker.func_wrap(WASI, "fd_fdstat_get", |_: u32, _: u32| BADF)?;
    if profile == Profile::Luau {
        return Ok(());
    }

    linker.func_wrap(WASI, "environ_get", |_: u32, _: u32| 0u32)?;
    linker.func_wrap(
        WASI,
        "environ_sizes_get",
        |mut caller: Caller<'_, Guest>, count: u32, bytes: u32| -> Result<u32> {
            write(&mut caller, count, &[0; 4])?;
            write(&mut caller, bytes, &[0; 4])?;
            Ok(0)
        },
    )?;
    linker.func_wrap(
        WASI,
        "clock_res_get",
        |mut caller: Caller<'_, Guest>, id: u32, dest: u32| -> Result<u32> {
            if id > 3 {
                return Ok(28);
            }
            write(&mut caller, dest, &1000u64.to_le_bytes())?;
            Ok(0)
        },
    )?;
    for name in [
        "fd_fdstat_set_flags",
        "fd_filestat_get",
        "fd_prestat_get",
        "fd_tell",
    ] {
        linker.func_wrap(WASI, name, |_: u32, _: u32| BADF)?;
    }
    for name in ["fd_prestat_dir_name", "path_unlink_file"] {
        linker.func_wrap(WASI, name, |_: u32, _: u32, _: u32| BADF)?;
    }
    linker.func_wrap(WASI, "fd_filestat_set_size", |_: u32, _: u64| BADF)?;
    linker.func_wrap(
        WASI,
        "fd_pread",
        |_: u32, _: u32, _: u32, _: u64, _: u32| BADF,
    )?;
    linker.func_wrap(WASI, "fd_read", |_: u32, _: u32, _: u32, _: u32| BADF)?;
    linker.func_wrap(
        WASI,
        "path_filestat_get",
        |_: u32, _: u32, _: u32, _: u32, _: u32| BADF,
    )?;
    linker.func_wrap(
        WASI,
        "path_open",
        |_: u32, _: u32, _: u32, _: u32, _: u32, _: u64, _: u64, _: u32, _: u32| BADF,
    )?;
    linker.func_wrap(
        WASI,
        "path_readlink",
        |_: u32, _: u32, _: u32, _: u32, _: u32, _: u32| BADF,
    )?;
    linker.func_wrap(WASI, "poll_oneoff", |_: u32, _: u32, _: u32, _: u32| NOSYS)?;
    linker.func_wrap(WASI, "proc_exit", |_: u32| -> Result<()> {
        bail!("guest requested exit")
    })?;
    Ok(())
}
