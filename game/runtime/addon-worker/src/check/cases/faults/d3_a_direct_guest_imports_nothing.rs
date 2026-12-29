#[test]
fn d3_a_direct_guest_imports_nothing() {
    let runtime = Runtime::new().unwrap();
    assert_eq!(
        refusal(&runtime, &direct("", PAGE_MEMORY, DIRECT_FUNCTIONS)),
        None
    );
    for (import, memory) in [
        (r#"(import "env" "x" (func))"#, PAGE_MEMORY),
        (
            r#"(import "env" "x" (memory 1 1))"#,
            r#"(export "memory" (memory 0))"#,
        ),
        (r#"(import "env" "x" (table 1 funcref))"#, PAGE_MEMORY),
        (r#"(import "env" "x" (global i32))"#, PAGE_MEMORY),
    ] {
        assert_eq!(
            admission(&runtime, &direct(import, memory, DIRECT_FUNCTIONS)),
            AdmissionError::Import("env.x".to_owned())
        );
    }
}
