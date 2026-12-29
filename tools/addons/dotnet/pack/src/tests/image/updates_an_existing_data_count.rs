#[test]
fn updates_an_existing_data_count() {
    let mut sections = vec![TYPES, IMPORTS_M_F, FUNCTIONS, MEMORY, EXPORTS];
    sections.extend([&[12u8, 1, 1][..], CODE_TRAP, DATA_ONE]);
    assert_eq!(pack(&join(&sections), 1, FRAMEWORK).unwrap(), expected());
}
