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
