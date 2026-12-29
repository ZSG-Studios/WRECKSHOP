#[test]
fn refuses_too_many_sections() {
    // `linked` has seven sections. Each empty custom section adds one.
    let with_custom = |count: usize| {
        let mut module = linked();
        module.extend([0, 1, 0].repeat(count));
        module
    };
    pack(&with_custom(SECTION_LIMIT - 7), 1, FRAMEWORK).unwrap();
    refused(&with_custom(SECTION_LIMIT - 6), 1, "more than 128 sections");
}
