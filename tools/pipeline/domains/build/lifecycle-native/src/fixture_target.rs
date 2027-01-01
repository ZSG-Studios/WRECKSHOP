// Read-only original junction comparison. No link creation/removal or policy changes.
use super::*;

pub fn compare(root: &Path, request: &Value) -> Result<Value> {
    // Never return underlying path/error text through the build helper's stderr.
    compare_inner(root, request).map_err(|_| "fixture target observation unavailable".into())
}

#[cfg(windows)]
fn compare_inner(root: &Path, request: &Value) -> Result<Value> {
    use std::os::windows::fs::MetadataExt;
    use std::path::Component;
    let linked = PathBuf::from(field(request,"linked")?);
    let expected = PathBuf::from(field(request,"target")?);
    let owned = root.join(".data");
    for path in [&linked, &expected] {
        require(path.is_absolute() && path.starts_with(&owned) && path.components().all(|part|
            matches!(part,Component::Prefix(_) | Component::RootDir | Component::Normal(_))),
            "nonordinary fixture input")?;
    }
    ordinary(linked.parent().ok_or("missing fixture parent")?,false)?;
    ordinary(&expected,false)?;
    let item = fs::symlink_metadata(&linked)?;
    // Inspect the junction without following a potentially unexpected target.
    let attributes = item.file_attributes();
    require(attributes & 0x410 == 0x410,
        "expected real directory reparse point")?;
    let actual = fs::read_link(&linked)?;
    require(actual.is_absolute() && actual.components().all(|part|
        matches!(part,Component::Prefix(_) | Component::RootDir | Component::Normal(_))),
        "nonordinary actual fixture target")?;
    // read_link may return the Windows verbatim namespace. Strip only that
    // namespace using the already pinned dependency; do not follow the target.
    let actual = dunce::simplified(&actual);
    let expected = dunce::simplified(&expected);
    // Compare Windows components rather than string separators. Keep the
    // original lexical destination and do not canonicalize through either path.
    let mut actual = actual.components();
    let mut expected = expected.components();
    let matches = loop {
        match (actual.next(), expected.next()) {
            (None, None) => break true,
            (Some(left), Some(right)) => {
                let left = left.as_os_str().to_str().ok_or("nontext fixture target")?;
                let right = right.as_os_str().to_str().ok_or("nontext expected target")?;
                if !left.eq_ignore_ascii_case(right) { break false; }
            }
            _ => break false,
        }
    };
    Ok(json!({"schemaVersion":1,"matches":matches}))
}

#[cfg(not(windows))]
fn compare_inner(_: &Path, _: &Value) -> Result<Value> {
    Err("Windows fixture target reader required".into())
}
