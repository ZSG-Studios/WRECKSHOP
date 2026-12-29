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
