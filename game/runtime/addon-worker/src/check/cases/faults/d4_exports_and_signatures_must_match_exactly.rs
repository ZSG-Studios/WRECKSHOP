#[test]
fn d4_exports_and_signatures_must_match_exactly() {
    let runtime = Runtime::new().unwrap();
    let buffer = r#"(func (export "wreck_buffer") (result i32) i32.const 1024)"#;
    let exchange = r#"(func (export "wreck_exchange") (param i32) (result i32) i32.const 0)"#;
    let with = |functions: String| direct("", PAGE_MEMORY, &functions);
    let exports = |missing: &[&str], unexpected: &[&str]| AdmissionError::Exports {
        missing: missing.iter().map(|name| (*name).to_owned()).collect(),
        unexpected: unexpected.iter().map(|name| (*name).to_owned()).collect(),
    };
    assert_eq!(
        refusal(&runtime, &with(format!("{buffer} {exchange}"))),
        None
    );
    assert_eq!(
        admission(&runtime, &with(exchange.to_owned())),
        exports(&["wreck_buffer"], &[])
    );
    assert_eq!(
        admission(&runtime, &with(buffer.to_owned())),
        exports(&["wreck_exchange"], &[])
    );
    let renamed = buffer.replace("wreck_buffer", "old_buffer");
    assert_eq!(
        admission(&runtime, &with(format!("{renamed} {exchange}"))),
        exports(&["wreck_buffer"], &["old_buffer"])
    );
    let wide = buffer.replace("(result i32) i32.const", "(result i64) i64.const");
    assert_eq!(
        admission(&runtime, &with(format!("{wide} {exchange}"))),
        AdmissionError::ExportType("wreck_buffer".to_owned())
    );
    let bare = exchange.replace("(param i32) ", "");
    assert_eq!(
        admission(&runtime, &with(format!("{buffer} {bare}"))),
        AdmissionError::ExportType("wreck_exchange".to_owned())
    );
}
