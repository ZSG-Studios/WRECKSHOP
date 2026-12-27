//! Checks finished artifacts against the source files. It takes nothing from the
//! writers: it lists the source folders itself and holds its own bounds.

use std::path::Path;

use wasmparser::{
    DataKind, ExternalKind, FuncType, Parser, Payload, RefType, TableInit, TypeRef, ValType,
    Validator,
};

use crate::{Result, files, shown};

const IMAGE_LIMIT: usize = 40 * 1024 * 1024;
const BUNDLE_LIMIT: usize = 4 * 1024 * 1024;
const ENTRY_LIMIT: usize = 65_536;
const IMAGE_COUNT: usize = 32;
const FRAMEWORK_COUNT: usize = 180;
const FRAMEWORK_BYTES: usize = 17_777_928;
/// 64 MiB of 64 KiB pages.
const MEMORY_MAXIMUM: u64 = 1024;
const TABLE_MAXIMUM: u64 = 65_536;
const WASI: &str = "wasi_snapshot_preview1";

/// WASI Preview 1 imports the host allows, as `parameters/results`, `i` for
/// `i32` and `I` for `i64`. The host denies file and descriptor calls, poll and
/// exit, gives an empty environment and supplies synthetic clocks.
const ALLOWED_IMPORTS: &[(&str, &str)] = &[
    ("environ_get", "ii/i"),
    ("environ_sizes_get", "ii/i"),
    ("clock_res_get", "ii/i"),
    ("clock_time_get", "iIi/i"),
    ("fd_close", "i/i"),
    ("fd_fdstat_get", "ii/i"),
    ("fd_fdstat_set_flags", "ii/i"),
    ("fd_filestat_get", "ii/i"),
    ("fd_filestat_set_size", "iI/i"),
    ("fd_pread", "iiiIi/i"),
    ("fd_prestat_get", "ii/i"),
    ("fd_prestat_dir_name", "iii/i"),
    ("fd_read", "iiii/i"),
    ("fd_seek", "iIii/i"),
    ("fd_tell", "ii/i"),
    ("fd_write", "iiii/i"),
    ("path_filestat_get", "iiiii/i"),
    ("path_open", "iiiiiIIii/i"),
    ("path_readlink", "iiiiii/i"),
    ("path_unlink_file", "iii/i"),
    ("poll_oneoff", "iiii/i"),
    ("proc_exit", "i/"),
];

/// The function exports, all required. `memory` is required too.
const EXPORTS: &[(&str, &str)] = &[
    ("_initialize", "/"),
    ("wreck_managed_alloc", "i/i"),
    ("wreck_managed_load", "i/i"),
    ("wreck_buffer", "/i"),
    ("wreck_exchange", "i/i"),
    ("wreck_managed_proof", "/i"),
    ("wreck_managed_features", "/i"),
    ("wreck_managed_ticks", "/i"),
];

/// `check-image` command. `folder` is the runtime's `lib` folder. CoreLib is
/// not in it, since it is linked into the module.
pub fn image_file(module: &Path, folder: &Path) -> Result<String> {
    let module = files::read(module, IMAGE_LIMIT)?;
    let names = files::assemblies(folder, FRAMEWORK_COUNT)?;
    if names.len() != FRAMEWORK_COUNT {
        return Err(format!(
            "{} framework assemblies, not {FRAMEWORK_COUNT}",
            names.len()
        ));
    }
    let mut framework = Vec::with_capacity(FRAMEWORK_BYTES);
    for name in names {
        let left = FRAMEWORK_BYTES - framework.len();
        framework.extend(files::read(&folder.join(name), left)?);
    }
    if framework.len() != FRAMEWORK_BYTES {
        return Err(format!(
            "the framework holds {} bytes, not {FRAMEWORK_BYTES}",
            framework.len()
        ));
    }
    image(&module, &framework)
}

fn signature(function: &FuncType) -> String {
    let letter = |value: &ValType| match value {
        ValType::I32 => 'i',
        ValType::I64 => 'I',
        _ => '?',
    };
    let params: String = function.params().iter().map(letter).collect();
    let results: String = function.results().iter().map(letter).collect();
    format!("{params}/{results}")
}

fn bounded(count: u32) -> Result<()> {
    if count as usize > ENTRY_LIMIT {
        return Err(format!("a section lists {count} entries"));
    }
    Ok(())
}

fn image(module: &[u8], framework: &[u8]) -> Result<String> {
    if module.len() > IMAGE_LIMIT {
        return Err(format!("the module exceeds {IMAGE_LIMIT} bytes"));
    }
    if !module.starts_with(b"\0asm\x01\0\0\0") {
        return Err("not a core Wasm module".into());
    }
    let fail = |error: wasmparser::BinaryReaderError| {
        format!("invalid module: {}", shown(&error.to_string()))
    };
    Validator::new().validate_all(module).map_err(fail)?;

    let mut types = Vec::new();
    let mut functions = Vec::new();
    let mut imports: Vec<&str> = Vec::new();
    let mut exports: Vec<&str> = Vec::new();
    let mut pages = None;
    let mut table = false;
    let mut memory = false;
    let mut last_segment = None;

    for payload in Parser::new(0).parse_all(module) {
        match payload.map_err(fail)? {
            Payload::TypeSection(section) => {
                bounded(section.count())?;
                for function in section.into_iter_err_on_gc_types() {
                    types.push(signature(&function.map_err(fail)?));
                }
            }
            Payload::ImportSection(section) => {
                bounded(section.count())?;
                for import in section.into_imports() {
                    let import = import.map_err(fail)?;
                    let name = import.name;
                    if import.module != WASI {
                        let module = shown(import.module);
                        return Err(format!("unexpected import module {module}"));
                    }
                    let TypeRef::Func(index) = import.ty else {
                        return Err(format!("import {} is not a function", shown(name)));
                    };
                    let Some(&(_, allowed)) = ALLOWED_IMPORTS.iter().find(|(n, _)| *n == name)
                    else {
                        return Err(format!("unexpected WASI import {}", shown(name)));
                    };
                    if imports.contains(&name) {
                        return Err(format!("duplicate WASI import {name}"));
                    }
                    if types.get(index as usize).map(String::as_str) != Some(allowed) {
                        return Err(format!("wrong signature for import {name}"));
                    }
                    imports.push(name);
                    functions.push(index);
                }
            }
            Payload::FunctionSection(section) => {
                bounded(section.count())?;
                for index in section {
                    functions.push(index.map_err(fail)?);
                }
            }
            Payload::TableSection(section) => {
                if section.count() != 1 {
                    return Err("expected one table".into());
                }
                for entry in section {
                    let entry = entry.map_err(fail)?;
                    let ty = entry.ty;
                    if ty.element_type != RefType::FUNCREF
                        || !matches!(entry.init, TableInit::RefNull)
                        || ty.table64
                        || ty.shared
                        || ty.maximum.is_none_or(|maximum| maximum > TABLE_MAXIMUM)
                    {
                        return Err("the table is not a bounded funcref table".into());
                    }
                    table = true;
                }
            }
            Payload::MemorySection(section) => {
                if section.count() != 1 {
                    return Err("expected one memory".into());
                }
                for ty in section {
                    let ty = ty.map_err(fail)?;
                    if ty.memory64
                        || ty.shared
                        || ty.page_size_log2.is_some()
                        || ty.maximum != Some(MEMORY_MAXIMUM)
                    {
                        return Err(format!(
                            "the memory is not private 32-bit memory of at most {MEMORY_MAXIMUM} pages"
                        ));
                    }
                    pages = Some(ty.initial);
                }
            }
            Payload::ExportSection(section) => {
                bounded(section.count())?;
                for export in section {
                    let export = export.map_err(fail)?;
                    let name = export.name;
                    if name == "memory" {
                        if export.kind != ExternalKind::Memory || export.index != 0 {
                            return Err("the memory export is not memory 0".into());
                        }
                        memory = true;
                        continue;
                    }
                    let Some(&(_, expected)) = EXPORTS.iter().find(|(n, _)| *n == name) else {
                        return Err(format!("unexpected export {}", shown(name)));
                    };
                    let index = export.index as usize;
                    if export.kind != ExternalKind::Func || index < imports.len() {
                        return Err(format!("export {name} is not a defined function"));
                    }
                    let found = functions
                        .get(index)
                        .and_then(|&ty| types.get(ty as usize))
                        .map(String::as_str);
                    if found != Some(expected) {
                        return Err(format!("wrong signature for export {name}"));
                    }
                    exports.push(name);
                }
            }
            Payload::StartSection { .. } => return Err("unexpected implicit startup".into()),
            Payload::DataSection(section) => {
                bounded(section.count())?;
                for segment in section {
                    let segment = segment.map_err(fail)?;
                    let passive = matches!(segment.kind, DataKind::Passive);
                    last_segment = Some((passive, segment.data));
                }
            }
            _ => {}
        }
    }

    // Export names are unique in a valid module, so this finds every gap.
    if let Some((name, _)) = EXPORTS.iter().find(|(name, _)| !exports.contains(name)) {
        return Err(format!("missing export {name}"));
    }
    if !memory {
        return Err("missing export memory".into());
    }
    if !table {
        return Err("missing table".into());
    }
    let pages = pages
        .filter(|&pages| pages > 0)
        .ok_or("missing initial memory")?;
    match last_segment {
        Some((true, data)) if data == framework => {}
        Some((true, data)) => {
            let at = data
                .iter()
                .zip(framework)
                .position(|(found, expected)| found != expected)
                .unwrap_or(data.len().min(framework.len()));
            return Err(format!(
                "the framework segment holds {} bytes, expected {}, first difference at {at}",
                data.len(),
                framework.len()
            ));
        }
        _ => return Err("the last data segment is not the passive framework".into()),
    }

    let unused: Vec<&str> = ALLOWED_IMPORTS
        .iter()
        .map(|&(name, _)| name)
        .filter(|name| !imports.contains(name))
        .collect();
    Ok(format!(
        "Mono WASI: {} bytes, {pages} initial pages, imports {}; unused allowed imports {}",
        module.len(),
        imports.join(" "),
        unused.join(" ")
    ))
}

/// `check-bundle` command. `expected` is in load order.
pub fn bundle_file(file: &Path, folder: &Path, expected: &[&str]) -> Result<String> {
    let bytes = files::read(file, BUNDLE_LIMIT)?;
    let found = files::assemblies(folder, IMAGE_COUNT)?;
    let mut wanted: Vec<&str> = expected.to_vec();
    wanted.sort_unstable();
    if found != wanted {
        return Err(format!(
            "the assembly folder holds {}, expected {}",
            shown(&found.join(", ")),
            shown(&wanted.join(", "))
        ));
    }
    let mut images = Vec::with_capacity(expected.len());
    for &name in expected {
        images.push((name, files::read(&folder.join(name), BUNDLE_LIMIT)?));
    }
    bundle(&bytes, &images)
}

/// Splits off `length` bytes and their zero padding to the next 4-byte boundary.
fn take<'a>(rest: &mut &'a [u8], length: u32) -> Result<&'a [u8]> {
    let length = length as usize;
    let padded = length
        .checked_next_multiple_of(4)
        .filter(|&padded| padded <= rest.len())
        .ok_or("the bundle is truncated")?;
    let bytes: &'a [u8] = rest;
    let (part, tail) = bytes.split_at(padded);
    *rest = tail;
    if part[length..].iter().any(|&byte| byte != 0) {
        return Err("the bundle has nonzero padding".into());
    }
    Ok(&part[..length])
}

fn word<'a>(rest: &mut &'a [u8]) -> Result<u32> {
    let bytes: &'a [u8] = rest;
    let (head, tail) = bytes.split_first_chunk().ok_or("the bundle is truncated")?;
    *rest = tail;
    Ok(u32::from_le_bytes(*head))
}

fn bundle(bytes: &[u8], images: &[(&str, Vec<u8>)]) -> Result<String> {
    if bytes.len() > BUNDLE_LIMIT {
        return Err(format!("the bundle exceeds {BUNDLE_LIMIT} bytes"));
    }
    let mut rest = bytes
        .strip_prefix(b"WRKD")
        .ok_or("the bundle has the wrong tag")?;
    if word(&mut rest)? != 1 {
        return Err("unknown bundle version".into());
    }
    let count = word(&mut rest)? as usize;
    if count == 0 || count > IMAGE_COUNT || count != images.len() {
        return Err(format!(
            "the bundle lists {count} assemblies, expected {}",
            images.len()
        ));
    }
    if word(&mut rest)? as usize != bytes.len() {
        return Err("the bundle size field is wrong".into());
    }
    for (name, image) in images {
        let name_length = word(&mut rest)?;
        let size = word(&mut rest)?;
        let found = take(&mut rest, name_length)?;
        if found != name.as_bytes() {
            return Err(format!(
                "expected assembly {}, found {}",
                shown(name),
                shown(&String::from_utf8_lossy(found))
            ));
        }
        let found = take(&mut rest, size)?;
        if found != image.as_slice() {
            return Err(format!("assembly {} changed", shown(name)));
        }
        if !found.starts_with(b"MZ") {
            return Err(format!("{} is not an assembly", shown(name)));
        }
    }
    if !rest.is_empty() {
        return Err("the bundle has trailing bytes".into());
    }
    Ok(format!(
        "bundle holds {count} assemblies, {} bytes",
        bytes.len()
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    const I32: u8 = 0x7F;
    const FRAMEWORK: &[u8] = b"onetwothree";

    /// A small module with the whole Mono ABI. Each test changes one part.
    struct Module {
        import: (&'static str, &'static str, u8),
        /// Name and type index of each defined function, exported in order.
        exports: Vec<(&'static str, u8)>,
        /// Limits of the one memory: flags, minimum and maximum.
        memory: Vec<u8>,
        segment: Vec<u8>,
        start: bool,
    }

    impl Default for Module {
        fn default() -> Self {
            Self {
                import: (WASI, "environ_get", 3),
                exports: vec![
                    ("_initialize", 0),
                    ("wreck_managed_alloc", 1),
                    ("wreck_managed_load", 1),
                    ("wreck_buffer", 2),
                    ("wreck_exchange", 1),
                    ("wreck_managed_proof", 2),
                    ("wreck_managed_features", 2),
                    ("wreck_managed_ticks", 2),
                ],
                memory: vec![1, 2, 0x80, 0x08], // 2 pages, at most 1024
                segment: FRAMEWORK.to_vec(),
                start: false,
            }
        }
    }

    // Short test values only, so every length is one byte.
    fn name(text: &str) -> Vec<u8> {
        [&[text.len() as u8], text.as_bytes()].concat()
    }

    fn section(module: &mut Vec<u8>, id: u8, body: Vec<u8>) {
        assert!(body.len() < 16_384);
        module.push(id);
        if body.len() < 128 {
            module.push(body.len() as u8);
        } else {
            module.extend([body.len() as u8 | 0x80, (body.len() >> 7) as u8]);
        }
        module.extend(body);
    }

    impl Module {
        fn bytes(&self) -> Vec<u8> {
            let mut module = b"\0asm\x01\0\0\0".to_vec();
            // ()->(), (i32)->i32, ()->i32, (i32,i32)->i32
            let types = vec![
                4, 0x60, 0, 0, 0x60, 1, I32, 1, I32, 0x60, 0, 1, I32, 0x60, 2, I32, I32, 1, I32,
            ];
            section(&mut module, 1, types);
            let (from, item, ty) = self.import;
            section(
                &mut module,
                2,
                [vec![1], name(from), name(item), vec![0, ty]].concat(),
            );
            let count = self.exports.len() as u8;
            let mut functions = vec![count];
            functions.extend(self.exports.iter().map(|&(_, ty)| ty));
            section(&mut module, 3, functions);
            section(&mut module, 4, vec![1, 0x70, 1, 1, 1]);
            section(&mut module, 5, [vec![1], self.memory.clone()].concat());
            let mut exports = [vec![count + 1], name("memory"), vec![2, 0]].concat();
            for (index, &(export, _)) in self.exports.iter().enumerate() {
                // Function 0 is the import.
                exports.extend([name(export), vec![0, index as u8 + 1]].concat());
            }
            section(&mut module, 7, exports);
            if self.start {
                section(&mut module, 8, vec![1]); // `_initialize`, type ()->()
            }
            let mut code = vec![count];
            for &(_, ty) in &self.exports {
                if ty == 0 {
                    code.extend([2, 0, 0x0B]);
                } else {
                    code.extend([4, 0, 0x41, 0, 0x0B]); // i32.const 0
                }
            }
            section(&mut module, 10, code);
            let data = [vec![1, 1, self.segment.len() as u8], self.segment.clone()].concat();
            section(&mut module, 11, data);
            module
        }
    }

    fn refused(module: &[u8], reason: &str) {
        let error = image(module, FRAMEWORK).unwrap_err();
        assert!(error.contains(reason), "expected {reason:?}, got {error:?}");
    }

    #[test]
    fn accepts_the_whole_mono_abi() {
        image(&Module::default().bytes(), FRAMEWORK).unwrap();
    }

    #[test]
    fn refuses_a_missing_export() {
        let mut module = Module::default();
        module.exports.pop();
        refused(&module.bytes(), "missing export wreck_managed_ticks");
    }

    #[test]
    fn refuses_an_extra_export() {
        let mut module = Module::default();
        module.exports.push(("copy_passive", 0));
        refused(&module.bytes(), "unexpected export copy_passive");
    }

    #[test]
    fn refuses_a_wrong_export_signature() {
        let mut module = Module::default();
        module.exports[3].1 = 1;
        refused(&module.bytes(), "wrong signature for export wreck_buffer");
    }

    #[test]
    fn refuses_a_wrong_import() {
        for (import, reason) in [
            (("env", "environ_get", 3), "unexpected import module env"),
            ((WASI, "sock_open", 3), "unexpected WASI import sock_open"),
            (
                (WASI, "environ_get", 1),
                "wrong signature for import environ_get",
            ),
        ] {
            let module = Module {
                import,
                ..Module::default()
            };
            refused(&module.bytes(), reason);
        }
    }

    #[test]
    fn refuses_wrong_memory_limits() {
        // No maximum, a 512-page maximum and no initial page.
        for memory in [vec![0, 2], vec![1, 2, 0x80, 0x04], vec![1, 0, 0x80, 0x08]] {
            let reason = if memory[1] == 0 {
                "missing initial memory"
            } else {
                "at most 1024 pages"
            };
            let module = Module {
                memory,
                ..Module::default()
            };
            refused(&module.bytes(), reason);
        }
    }

    #[test]
    fn refuses_a_start_function() {
        let module = Module {
            start: true,
            ..Module::default()
        };
        refused(&module.bytes(), "unexpected implicit startup");
    }

    #[test]
    fn refuses_a_missing_changed_or_reordered_framework() {
        // One assembly left out, one byte changed and two swapped.
        for segment in [&b"onethree"[..], b"onetwothreE", b"twoonethree"] {
            let module = Module {
                segment: segment.to_vec(),
                ..Module::default()
            };
            refused(&module.bytes(), "framework segment");
        }
    }

    #[test]
    fn refuses_truncated_and_oversized_modules() {
        let module = Module::default().bytes();
        refused(&module[..module.len() - 1], "invalid module");
        refused(&vec![0; IMAGE_LIMIT + 1], "exceeds");
    }

    #[test]
    fn escapes_a_name_from_the_input() {
        let mut module = Module::default();
        module.exports.push(("a\n\u{1b}b", 0));
        let error = image(&module.bytes(), FRAMEWORK).unwrap_err();
        assert_eq!(error, r"unexpected export a\n\u{1b}b");
    }

    /// `a.dll` holding `MZ1` and `b.dll` holding `MZ22`.
    const BUNDLE: &[u8] = &[
        b'W', b'R', b'K', b'D', 1, 0, 0, 0, 2, 0, 0, 0, 56, 0, 0, 0, // header
        5, 0, 0, 0, 3, 0, 0, 0, b'a', b'.', b'd', b'l', b'l', 0, 0, 0, b'M', b'Z', b'1', 0, //
        5, 0, 0, 0, 4, 0, 0, 0, b'b', b'.', b'd', b'l', b'l', 0, 0, 0, b'M', b'Z', b'2', b'2',
    ];

    fn sources() -> Vec<(&'static str, Vec<u8>)> {
        vec![("a.dll", b"MZ1".to_vec()), ("b.dll", b"MZ22".to_vec())]
    }

    fn refused_bundle(bytes: &[u8], images: &[(&str, Vec<u8>)], reason: &str) {
        let error = bundle(bytes, images).unwrap_err();
        assert!(error.contains(reason), "expected {reason:?}, got {error:?}");
    }

    #[test]
    fn accepts_the_matching_bundle() {
        bundle(BUNDLE, &sources()).unwrap();
    }

    #[test]
    fn refuses_a_missing_changed_or_reordered_assembly() {
        let mut missing = sources();
        missing.pop();
        refused_bundle(BUNDLE, &missing, "lists 2 assemblies, expected 1");
        let mut changed = sources();
        changed[1].1[3] = b'3';
        refused_bundle(BUNDLE, &changed, "assembly b.dll changed");
        let mut reordered = sources();
        reordered.reverse();
        refused_bundle(BUNDLE, &reordered, "expected assembly b.dll, found a.dll");
    }

    #[test]
    fn refuses_a_truncated_bundle() {
        // Cut in the header, then in the last image with a matching size field.
        refused_bundle(&BUNDLE[..10], &sources(), "truncated");
        let mut cut = BUNDLE[..52].to_vec();
        cut[12] = 52;
        refused_bundle(&cut, &sources(), "truncated");
        refused_bundle(&BUNDLE[..52], &sources(), "size field is wrong");
    }

    #[test]
    fn refuses_a_wrong_tag_version_and_padding() {
        for (at, reason) in [
            (0, "wrong tag"),
            (4, "unknown bundle version"),
            (29, "nonzero padding"),
        ] {
            let mut bytes = BUNDLE.to_vec();
            bytes[at] = 9;
            refused_bundle(&bytes, &sources(), reason);
        }
    }

    #[test]
    fn refuses_an_oversized_bundle() {
        refused_bundle(&vec![0; BUNDLE_LIMIT + 1], &sources(), "exceeds");
    }
}
