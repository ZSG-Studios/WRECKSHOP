//! Adapt Cargo's Windows GNU tool names and LLVM target triple to Zig's CLI.
use std::{env, ffi::OsStr, io, process::Command};

fn main() -> io::Result<()> {
    let binary = env::current_exe()?;
    let tool = match binary.file_stem().and_then(OsStr::to_str) {
        Some("dlltool") => "dlltool",
        Some("zig-cc") => "cc",
        Some("zig-cxx") => "c++",
        Some("zig-ar") => "ar",
        _ => return Err(io::Error::other("unknown Windows tool name")),
    };
    let mut zig = Command::new("zig.exe");
    zig.arg(tool);
    for arg in env::args_os().skip(1) {
        if arg == "--target=x86_64-pc-windows-gnu" {
            zig.arg("--target=x86_64-windows-gnu");
        } else {
            zig.arg(arg);
        }
    }
    std::process::exit(zig.status()?.code().unwrap_or(1));
}
