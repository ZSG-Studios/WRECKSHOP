#[test]
fn refuses_a_start_function() {
    let module = Module {
        start: true,
        ..Module::default()
    };
    refused(&module.bytes(), "unexpected implicit startup");
}
