//! Adds the framework assemblies to the linked Mono reactor as one passive data
//! segment and gives `copy_passive` the `memory.init` that reads it. No index
//! changes: every other section keeps its bytes.

use std::{ops::Range, path::Path};

use wasmparser::{ExternalKind, Parser, Payload, Validator};

use crate::{Result, files, output, shown};

/// The linked module must be smaller than this.
const LINKED_LIMIT: usize = 16 * 1024 * 1024;
const IMAGE_LIMIT: usize = 40 * 1024 * 1024;
const SECTION_LIMIT: usize = 128;
/// Facts of the pinned .NET 11.0.1 build. A runtime update changes them.
const IMPORTS: u32 = 22;
const FRAMEWORK_COUNT: usize = 180;
const FRAMEWORK_BYTES: usize = 17_777_928;
const LIST_LIMIT: usize = 64 * 1024;

const HEADER: &[u8; 8] = b"\0asm\x01\0\0\0";
const MARKER: &str = "copy_passive";
/// No locals, `unreachable`, `end`.
const TRAP: &[u8] = &[0x00, 0x00, 0x0B];

const IMPORT: u8 = 2;
const EXPORT: u8 = 7;
const CODE: u8 = 10;
const DATA: u8 = 11;
const DATA_COUNT: u8 = 12;

/// `image` command. `list` names one framework assembly per line, in the order
/// of `framework.h`. CoreLib is its last line and is linked in, not packed.
pub fn write(linked: &Path, list: &Path, folder: &Path, module: &Path) -> Result<String> {
    let linked = files::read(linked, LINKED_LIMIT)?;
    let list = String::from_utf8(files::read(list, LIST_LIMIT)?)
        .map_err(|_| "the framework list is not text".to_string())?;
    let names: Vec<&str> = list.lines().collect();
    if names.len() != FRAMEWORK_COUNT + 1 {
        return Err(format!(
            "the framework list has {} names, not {}",
            names.len(),
            FRAMEWORK_COUNT + 1
        ));
    }

    let mut framework = Vec::with_capacity(FRAMEWORK_BYTES);
    for name in &names[..FRAMEWORK_COUNT] {
        if !is_file_name(name) {
            return Err(format!("bad assembly name {name:?}"));
        }
        let left = FRAMEWORK_BYTES - framework.len();
        framework.extend(files::read(&folder.join(name), left)?);
    }
    if framework.len() != FRAMEWORK_BYTES {
        return Err(format!(
            "the framework holds {} bytes, not {FRAMEWORK_BYTES}",
            framework.len()
        ));
    }

    let packed = pack(&linked, IMPORTS, &framework)?;
    output::create(module, &packed)?;
    Ok(format!(
        "packed {} framework bytes into {} module bytes",
        framework.len(),
        packed.len()
    ))
}

fn is_file_name(name: &str) -> bool {
    name.len() > 4
        && name.ends_with(".dll")
        && !name.starts_with('.')
        && name
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || b"._-".contains(&byte))
}

struct Section {
    id: u8,
    body: Vec<u8>,
}

/// What the rewrite needs to know about the linked module.
#[derive(Default)]
struct Linked<'a> {
    sections: Vec<Section>,
    imports: u32,
    exports: Vec<(&'a str, ExternalKind, u32)>,
    functions: Vec<&'a [u8]>,
    segments: u32,
}

fn read(bytes: &[u8]) -> Result<Linked<'_>> {
    if bytes.len() >= LINKED_LIMIT {
        return Err(format!("the linked module reaches {LINKED_LIMIT} bytes"));
    }
    if !bytes.starts_with(HEADER) {
        return Err("the linked file is not a core Wasm module".into());
    }
    let fail = |error: wasmparser::BinaryReaderError| {
        format!("invalid linked module: {}", shown(&error.to_string()))
    };
    Validator::new().validate_all(bytes).map_err(fail)?;

    let mut linked = Linked::default();
    for payload in Parser::new(0).parse_all(bytes) {
        let payload = payload.map_err(fail)?;
        if let Some((id, range)) = payload.as_section() {
            if linked.sections.len() == SECTION_LIMIT {
                return Err(format!("more than {SECTION_LIMIT} sections"));
            }
            let body = slice(bytes, range)?.to_vec();
            linked.sections.push(Section { id, body });
        }
        match payload {
            Payload::ImportSection(imports) => {
                for import in imports.into_imports() {
                    import.map_err(fail)?;
                    linked.imports += 1;
                }
            }
            Payload::ExportSection(exports) => {
                for export in exports {
                    let export = export.map_err(fail)?;
                    linked
                        .exports
                        .push((export.name, export.kind, export.index));
                }
            }
            Payload::CodeSectionEntry(body) => linked.functions.push(body.as_bytes()),
            Payload::DataSection(data) => linked.segments = data.count(),
            _ => {}
        }
    }
    Ok(linked)
}

fn slice(bytes: &[u8], range: Range<u64>) -> Result<&[u8]> {
    usize::try_from(range.start)
        .ok()
        .zip(usize::try_from(range.end).ok())
        .and_then(|(start, end)| bytes.get(start..end))
        .ok_or_else(|| "a section ends outside the module".into())
}

fn pack(bytes: &[u8], imports: u32, framework: &[u8]) -> Result<Vec<u8>> {
    let mut linked = read(bytes)?;
    if linked.imports != imports {
        return Err(format!(
            "the linked module has {} imports, not {imports}",
            linked.imports
        ));
    }
    let segment = linked.segments;
    if segment == 0 || segment >= 65_536 {
        return Err(format!("unexpected data segment count {segment}"));
    }

    let mut marker = None;
    let mut exports = Vec::new();
    let mut count = 0;
    for &(name, kind, index) in &linked.exports {
        if name == MARKER {
            // Export names are unique in a valid module.
            if kind != ExternalKind::Func || index < imports {
                return Err(format!("{MARKER} is not a defined function"));
            }
            marker = Some((index - imports) as usize);
            continue;
        }
        put_frame(&mut exports, name.as_bytes());
        put_u32(&mut exports, kind_byte(kind));
        put_u32(&mut exports, index);
        count += 1;
    }
    let marker = marker.ok_or_else(|| format!("no {MARKER} export"))?;
    if linked.functions.get(marker) != Some(&TRAP) {
        return Err(format!("{MARKER} is not the trapping placeholder"));
    }

    // No locals, local.get 0, 1 and 2, memory.init <segment> memory 0, end.
    let mut copy = vec![0x00, 0x20, 0x00, 0x20, 0x01, 0x20, 0x02, 0xFC, 0x08];
    put_u32(&mut copy, segment);
    copy.extend([0x00, 0x0B]);
    let mut code = Vec::new();
    put_u32(&mut code, linked.functions.len() as u32);
    for (index, function) in linked.functions.iter().enumerate() {
        put_frame(&mut code, if index == marker { &copy } else { *function });
    }

    let mut export_body = Vec::new();
    put_u32(&mut export_body, count);
    export_body.extend(exports);

    let old_count = encoded(segment);
    let new_count = encoded(segment + 1);
    let mut has_data_count = false;
    for section in &mut linked.sections {
        match section.id {
            EXPORT => section.body = std::mem::take(&mut export_body),
            CODE => section.body = std::mem::take(&mut code),
            DATA => {
                let segments = section
                    .body
                    .strip_prefix(old_count.as_slice())
                    .ok_or("the data segment count is not minimally encoded")?;
                let mut data = new_count.clone();
                data.extend_from_slice(segments);
                data.push(0x01); // passive
                put_frame(&mut data, framework);
                section.body = data;
            }
            DATA_COUNT => {
                if section.body != old_count {
                    return Err("the data count section disagrees with the data section".into());
                }
                section.body = new_count.clone();
                has_data_count = true;
            }
            _ => {}
        }
    }
    let position = |id: u8| {
        linked
            .sections
            .iter()
            .position(|section| section.id == id)
            .ok_or_else(|| format!("the linked module has no section {id}"))
    };
    position(IMPORT)?;
    position(EXPORT)?;
    position(DATA)?;
    let code_position = position(CODE)?;
    if !has_data_count {
        let body = new_count;
        linked.sections.insert(
            code_position,
            Section {
                id: DATA_COUNT,
                body,
            },
        );
    }

    let mut packed = HEADER.to_vec();
    for section in &linked.sections {
        put_u32(&mut packed, u32::from(section.id));
        put_frame(&mut packed, &section.body);
    }
    if packed.len() > IMAGE_LIMIT {
        return Err(format!("the packed module exceeds {IMAGE_LIMIT} bytes"));
    }
    Validator::new().validate_all(&packed).map_err(|error| {
        format!(
            "the packed module is invalid: {}",
            shown(&error.to_string())
        )
    })?;
    Ok(packed)
}

fn kind_byte(kind: ExternalKind) -> u32 {
    match kind {
        ExternalKind::Func | ExternalKind::FuncExact => 0,
        ExternalKind::Table => 1,
        ExternalKind::Memory => 2,
        ExternalKind::Global => 3,
        ExternalKind::Tag => 4,
    }
}

/// Unsigned LEB128, always minimal. Every value here is below the 40 MiB bound.
fn put_u32(out: &mut Vec<u8>, mut value: u32) {
    while value >= 0x80 {
        out.push(value as u8 | 0x80);
        value >>= 7;
    }
    out.push(value as u8);
}

fn encoded(value: u32) -> Vec<u8> {
    let mut out = Vec::new();
    put_u32(&mut out, value);
    out
}

fn put_frame(out: &mut Vec<u8>, bytes: &[u8]) {
    put_u32(out, bytes.len() as u32);
    out.extend_from_slice(bytes);
}

#[cfg(test)]
mod tests {
    use super::*;

    const FRAMEWORK: &[u8] = &[1, 2, 3];

    // Hand-written sections of a module with one imported and one defined function.
    const TYPES: &[u8] = &[1, 10, 2, 0x60, 0, 0, 0x60, 3, 0x7F, 0x7F, 0x7F, 0];
    const IMPORTS_M_F: &[u8] = &[2, 7, 1, 1, b'm', 1, b'f', 0, 0];
    const FUNCTIONS: &[u8] = &[3, 2, 1, 1];
    const MEMORY: &[u8] = &[5, 3, 1, 0, 1];
    const EXPORTS: &[u8] = &[
        7, 25, 2, 6, b'm', b'e', b'm', b'o', b'r', b'y', 2, 0, 12, b'c', b'o', b'p', b'y', b'_',
        b'p', b'a', b's', b's', b'i', b'v', b'e', 0, 1,
    ];
    const CODE_TRAP: &[u8] = &[10, 5, 1, 3, 0, 0x00, 0x0B];
    const DATA_ONE: &[u8] = &[11, 7, 1, 0, 0x41, 0, 0x0B, 1, 0xAA];

    fn join(sections: &[&[u8]]) -> Vec<u8> {
        let mut module = b"\0asm\x01\0\0\0".to_vec();
        for section in sections {
            module.extend_from_slice(section);
        }
        module
    }

    fn linked() -> Vec<u8> {
        join(&[
            TYPES,
            IMPORTS_M_F,
            FUNCTIONS,
            MEMORY,
            EXPORTS,
            CODE_TRAP,
            DATA_ONE,
        ])
    }

    fn expected() -> Vec<u8> {
        join(&[
            TYPES,
            IMPORTS_M_F,
            FUNCTIONS,
            MEMORY,
            &[7, 10, 1, 6, b'm', b'e', b'm', b'o', b'r', b'y', 2, 0],
            &[12, 1, 2],
            &[
                10, 14, 1, 12, 0, 0x20, 0, 0x20, 1, 0x20, 2, 0xFC, 0x08, 1, 0, 0x0B,
            ],
            &[11, 12, 2, 0, 0x41, 0, 0x0B, 1, 0xAA, 1, 3, 1, 2, 3],
        ])
    }

    fn refused(module: &[u8], imports: u32, reason: &str) {
        let error = pack(module, imports, FRAMEWORK).unwrap_err();
        assert!(error.contains(reason), "expected {reason:?}, got {error:?}");
    }

    #[test]
    fn packs_a_small_module_to_the_expected_bytes() {
        assert_eq!(pack(&linked(), 1, FRAMEWORK).unwrap(), expected());
    }

    #[test]
    fn updates_an_existing_data_count() {
        let mut sections = vec![TYPES, IMPORTS_M_F, FUNCTIONS, MEMORY, EXPORTS];
        sections.extend([&[12u8, 1, 1][..], CODE_TRAP, DATA_ONE]);
        assert_eq!(pack(&join(&sections), 1, FRAMEWORK).unwrap(), expected());
    }

    #[test]
    fn refuses_another_import_count() {
        refused(&linked(), 22, "has 1 imports, not 22");
    }

    #[test]
    fn refuses_a_missing_marker() {
        let exports: &[u8] = &[7, 10, 1, 6, b'm', b'e', b'm', b'o', b'r', b'y', 2, 0];
        let module = join(&[
            TYPES,
            IMPORTS_M_F,
            FUNCTIONS,
            MEMORY,
            exports,
            CODE_TRAP,
            DATA_ONE,
        ]);
        refused(&module, 1, "no copy_passive export");
    }

    #[test]
    fn refuses_a_marker_with_another_body() {
        // `end` alone, without `unreachable`.
        let code: &[u8] = &[10, 4, 1, 2, 0, 0x0B];
        let module = join(&[
            TYPES,
            IMPORTS_M_F,
            FUNCTIONS,
            MEMORY,
            EXPORTS,
            code,
            DATA_ONE,
        ]);
        refused(&module, 1, "not the trapping placeholder");
    }

    #[test]
    fn refuses_too_many_sections() {
        // `linked` has seven sections. Each empty custom section adds one.
        let with_custom = |count: usize| {
            let mut module = linked();
            module.extend([0, 1, 0].repeat(count));
            module
        };
        pack(&with_custom(SECTION_LIMIT - 7), 1, FRAMEWORK).unwrap();
        refused(&with_custom(SECTION_LIMIT - 6), 1, "more than 128 sections");
    }

    #[test]
    fn refuses_truncated_and_foreign_files() {
        let module = linked();
        refused(&module[..module.len() - 1], 1, "invalid linked module");
        refused(b"MZ", 1, "not a core Wasm module");
    }

    #[test]
    fn refuses_an_oversized_module() {
        refused(&vec![0; LINKED_LIMIT], 1, "reaches");
    }

    #[test]
    fn accepts_only_plain_assembly_names() {
        assert!(is_file_name("System.Runtime.dll"));
        for name in [".dll", "../a.dll", "a\\b.dll", "a.exe", "é.dll"] {
            assert!(!is_file_name(name), "{name}");
        }
    }
}
