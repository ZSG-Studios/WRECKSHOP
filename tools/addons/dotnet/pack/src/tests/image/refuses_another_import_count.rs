#[test]
fn refuses_another_import_count() {
    refused(&linked(), 22, "has 1 imports, not 22");
}
