//! Run Zig's C, C++ and archive commands under the tool names given to the `cc` crate.
use std::{env, ffi::OsStr, io, path::PathBuf, process::Command};

fn main() -> io::Result<()> {
    let binary = env::current_exe()?;
    let tool = match binary.file_stem().and_then(OsStr::to_str) {
        Some("zig-cc") => "cc",
        Some("zig-cxx") => "c++",
        Some("zig-ar") => "ar",
        _ => return Err(io::Error::other("unknown Windows tool name")),
    };
    // The workspace names the pinned Zig, so a Zig on PATH is never used.
    let library = env::var_os("ZIG_LIB_DIR")
        .map(PathBuf::from)
        .ok_or_else(|| io::Error::other("ZIG_LIB_DIR is not set"))?;
    let mut zig = Command::new(library.with_file_name("zig.exe"));
    zig.arg(tool);
    for arg in env::args_os().skip(1) {
        // `cc` passes this Clang triple for Rust's LLVM target. Zig spells it differently.
        if arg == "--target=x86_64-pc-windows-gnu" {
            zig.arg("--target=x86_64-windows-gnu");
        } else {
            zig.arg(arg);
        }
    }
    std::process::exit(zig.status()?.code().unwrap_or(1));
}
