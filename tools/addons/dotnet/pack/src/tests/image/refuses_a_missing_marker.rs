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
