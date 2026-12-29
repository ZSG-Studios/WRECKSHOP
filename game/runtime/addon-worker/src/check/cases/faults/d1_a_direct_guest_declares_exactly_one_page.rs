#[test]
fn d1_a_direct_guest_declares_exactly_one_page() {
    let runtime = Runtime::new().unwrap();
    let with = |memory: &str| direct("", memory, DIRECT_FUNCTIONS);
    assert_eq!(refusal(&runtime, &with(PAGE_MEMORY)), None);
    for (memory, minimum, maximum) in [
        (r#"(memory (export "memory") 1)"#, 1, None),
        (r#"(memory (export "memory") 1 2)"#, 1, Some(2)),
        (r#"(memory (export "memory") 2 2)"#, 2, Some(2)),
    ] {
        assert_eq!(
            admission(&runtime, &with(memory)),
            AdmissionError::Memory { minimum, maximum }
        );
    }
    for memory in ["", "(memory 1 1)"] {
        assert_eq!(
            admission(&runtime, &with(memory)),
            AdmissionError::Exports {
                missing: vec!["memory".to_owned()],
                unexpected: Vec::new(),
            }
        );
    }
}
