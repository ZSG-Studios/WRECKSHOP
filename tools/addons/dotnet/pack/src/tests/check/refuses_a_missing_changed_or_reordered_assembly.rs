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
