//! What a module may declare. Everything here is read before instantiation.

use super::{Profile, State};
use std::fmt;
use wasmtime::{ExternType, Linker, MemoryType, Module};

/// An exported function with `i32` parameters and results only.
struct Function {
    name: &'static str,
    params: usize,
    results: usize,
}

const fn function(name: &'static str, params: usize, results: usize) -> Function {
    Function {
        name,
        params,
        results,
    }
}

const EXCHANGE: &[Function] = &[
    function("wreck_buffer", 0, 1),
    function("wreck_exchange", 1, 1),
];
const SCRIPT: &[Function] = &[function("_initialize", 0, 0), function("wreck_load", 1, 1)];
const MANAGED: &[Function] = &[
    function("_initialize", 0, 0),
    function("wreck_managed_alloc", 1, 1),
    function("wreck_managed_load", 1, 1),
    function("wreck_managed_proof", 0, 1),
    function("wreck_managed_features", 0, 1),
    function("wreck_managed_ticks", 0, 1),
];

#[derive(Debug, PartialEq, Eq)]
pub(crate) enum AdmissionError {
    /// An import on a profile that has none.
    Import(String),
    /// An import outside the profile's host functions, or with another signature.
    Imports(String),
    Exports {
        missing: Vec<String>,
        unexpected: Vec<String>,
    },
    ExportType(String),
    Memory {
        minimum: u64,
        maximum: Option<u64>,
    },
}

impl fmt::Display for AdmissionError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Import(name) => write!(f, "import {} is not allowed", name.escape_debug()),
            Self::Imports(message) => f.write_str(message),
            Self::Exports {
                missing,
                unexpected,
            } => write!(
                f,
                "missing exports {missing:?}, unexpected exports {unexpected:?}"
            ),
            Self::ExportType(name) => write!(f, "export {name} has the wrong type"),
            Self::Memory { minimum, maximum } => write!(
                f,
                "memory declares minimum {minimum} and maximum {maximum:?} pages, outside the profile"
            ),
        }
    }
}

impl std::error::Error for AdmissionError {}

pub(super) fn admit(
    linker: &Linker<State>,
    module: &Module,
    profile: Profile,
) -> Result<(), AdmissionError> {
    if profile == Profile::Direct
        && let Some(import) = module.imports().next()
    {
        let name = format!("{}.{}", import.module(), import.name());
        return Err(AdmissionError::Import(name));
    }
    // Resolves every import against the profile's host functions without running code.
    linker
        .instantiate_pre(module)
        .map_err(|error| AdmissionError::Imports(format!("{error:#}")))?;
    exports(module, profile)
}

fn exports(module: &Module, profile: Profile) -> Result<(), AdmissionError> {
    let extra: &[Function] = match profile {
        Profile::Direct => &[],
        Profile::Luau => SCRIPT,
        Profile::Dotnet => MANAGED,
    };
    let functions = || EXCHANGE.iter().chain(extra);
    let names = || std::iter::once("memory").chain(functions().map(|function| function.name));

    let missing: Vec<String> = names()
        .filter(|name| module.get_export(name).is_none())
        .map(str::to_owned)
        .collect();
    let unexpected: Vec<String> = module
        .exports()
        .filter(|export| names().all(|name| name != export.name()))
        .map(|export| export.name().to_owned())
        .collect();
    if !missing.is_empty() || !unexpected.is_empty() {
        return Err(AdmissionError::Exports {
            missing,
            unexpected,
        });
    }

    for function in functions() {
        let matches = match module.get_export(function.name) {
            Some(ExternType::Func(kind)) => {
                kind.params().len() == function.params
                    && kind.results().len() == function.results
                    && kind
                        .params()
                        .chain(kind.results())
                        .all(|value| value.is_i32())
            }
            _ => false,
        };
        if !matches {
            return Err(AdmissionError::ExportType(function.name.to_owned()));
        }
    }
    match module.get_export("memory") {
        Some(ExternType::Memory(kind)) => memory(&kind, profile),
        _ => Err(AdmissionError::ExportType("memory".to_owned())),
    }
}

/// Direct guests declare exactly one page. The interpreters' declared maximum is
/// checked later, and the store limiter bounds their growth.
fn memory(kind: &MemoryType, profile: Profile) -> Result<(), AdmissionError> {
    let allowed = !kind.is_64()
        && !kind.is_shared()
        && match profile {
            Profile::Direct => {
                kind.page_size() == 65536 && kind.minimum() == 1 && kind.maximum() == Some(1)
            }
            Profile::Luau | Profile::Dotnet => kind
                .minimum()
                .checked_mul(kind.page_size())
                .is_some_and(|bytes| bytes <= profile.memory_limit() as u64),
        };
    if allowed {
        Ok(())
    } else {
        Err(AdmissionError::Memory {
            minimum: kind.minimum(),
            maximum: kind.maximum(),
        })
    }
}
