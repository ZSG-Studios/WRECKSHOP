    #[test]
    fn rejects_excess_memory_and_incomplete_exchange_buffers() {
        let runtime = Runtime::new().unwrap();
        let large = direct("", r#"(memory (export "memory") 65 65)"#, DIRECT_FUNCTIONS);
        assert_eq!(
            refusal(&runtime, &large, Profile::Direct),
            Some(OpenError::Admission(AdmissionError::Memory {
                minimum: 65,
                maximum: Some(65)
            }))
        );
        let buffer_at = |offset: u32| {
            let functions = format!(
                r#"(func (export "wreck_buffer") (result i32) i32.const {offset})
                (func (export "wreck_exchange") (param i32) (result i32) i32.const 0)"#
            );
            direct("", r#"(memory (export "memory") 1 1)"#, &functions)
        };
        assert_eq!(
            refusal(&runtime, &buffer_at(65473), Profile::Direct),
            Some(OpenError::InvalidBuffer)
        );
        assert_eq!(refusal(&runtime, &buffer_at(65472), Profile::Direct), None);
    }
