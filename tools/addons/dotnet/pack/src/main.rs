//! Build-time tool for the .NET runtime. `image` and `bundle` write an artifact,
//! `check-image` and `check-bundle` read it back against the source files.

mod bundle;
mod check;
mod files;
mod image;

use std::{env, path::Path, process::ExitCode};

pub type Result<T> = std::result::Result<T, String>;

const USAGE: &str = "usage:
  image <linked.wasm> <framework.txt> <framework folder> <output.wasm>
  check-image <dotnet.wasm> <framework folder>
  bundle <output> <assembly folder> <entry.dll> <expected.dll>...
  check-bundle <bundle> <assembly folder> <expected.dll>...";

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match run(&args) {
        Ok(report) => {
            println!("{report}");
            ExitCode::SUCCESS
        }
        Err(error) => {
            eprintln!("wreckshop-dotnet-pack: {error}");
            ExitCode::FAILURE
        }
    }
}

fn run(args: &[&str]) -> Result<String> {
    match *args {
        ["image", linked, list, folder, output] => image::write(
            Path::new(linked),
            Path::new(list),
            Path::new(folder),
            Path::new(output),
        ),
        ["check-image", module, folder] => check::image_file(Path::new(module), Path::new(folder)),
        ["bundle", output, folder, entry, ref expected @ ..] if !expected.is_empty() => {
            bundle::write(Path::new(output), Path::new(folder), entry, expected)
        }
        ["check-bundle", file, folder, ref expected @ ..] if !expected.is_empty() => {
            check::bundle_file(Path::new(file), Path::new(folder), expected)
        }
        _ => Err(USAGE.into()),
    }
}
