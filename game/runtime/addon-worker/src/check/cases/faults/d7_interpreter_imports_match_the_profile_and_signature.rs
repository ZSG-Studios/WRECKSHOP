#[test]
fn d7_interpreter_imports_match_the_profile_and_signature() {
    let runtime = Runtime::new().unwrap();
    let import = |name: &str, signature: &str| {
        let import = format!(r#"(import "wasi_snapshot_preview1" "{name}" (func {signature}))"#);
        script(&import, "i32.const 1")
    };
    let listed = import("fd_close", "(param i32) (result i32)");
    assert_eq!(script_refusal(&runtime, &listed), None);
    for (name, signature) in [
        ("fd_close", "(param i64) (result i32)"),
        ("environ_get", "(param i32 i32) (result i32)"),
    ] {
        assert!(matches!(
            script_refusal(&runtime, &import(name, signature)),
            Some(OpenError::Admission(AdmissionError::Imports(message)))
                if message.contains(name)
        ));
    }
}
