//! Build-time tool for the .NET runtime. `image` and `bundle` write an artifact,
//! `check-image` and `check-bundle` read it back against the source files.

mod bundle;
mod check;
mod files;
mod image;
mod output;

use std::{env, ffi::OsString, path::Path, process::ExitCode};

pub type Result<T> = std::result::Result<T, String>;

const USAGE: &str = "usage:
  image <linked.wasm> <framework.txt> <framework folder> <output.wasm>
  check-image <dotnet.wasm> <framework folder>
  bundle <output> <assembly folder> <entry.dll> <expected.dll>...
  check-bundle <bundle> <assembly folder> <expected.dll>...";

fn main() -> ExitCode {
    let report = arguments(env::args_os().skip(1)).and_then(|args| {
        let args: Vec<&str> = args.iter().map(String::as_str).collect();
        run(&args)
    });
    match report {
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

/// Shows text that came from an input file on one line, so it cannot forge or
/// recolor output. Printable ASCII is unchanged.
pub fn shown(text: &str) -> String {
    text.chars()
        .map(|c| {
            if c == ' ' || c.is_ascii_graphic() {
                c.to_string()
            } else {
                c.escape_default().to_string()
            }
        })
        .collect()
}

fn arguments(args: impl Iterator<Item = OsString>) -> Result<Vec<String>> {
    args.map(|arg| {
        arg.into_string()
            .map_err(|arg| format!("argument is not Unicode: {}", shown(&arg.to_string_lossy())))
    })
    .collect()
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

#[cfg(test)]
mod tests {
    use super::*;

    /// An unpaired surrogate.
    #[cfg(windows)]
    fn not_unicode() -> OsString {
        std::os::windows::ffi::OsStringExt::from_wide(&[u16::from(b'a'), 0xD800])
    }

    /// A stray byte.
    #[cfg(unix)]
    fn not_unicode() -> OsString {
        std::os::unix::ffi::OsStringExt::from_vec(vec![b'a', 0xFF])
    }

    #[test]
    fn refuses_an_argument_that_is_not_unicode() {
        let good = OsString::from("image");
        assert_eq!(arguments([good.clone()].into_iter()).unwrap(), ["image"]);
        let error = arguments([good, not_unicode()].into_iter()).unwrap_err();
        assert!(error.starts_with("argument is not Unicode: a"), "{error}");
    }
}
