    #[test]
    fn b4_the_whole_exchange_buffer_must_fit() {
        let runtime = Runtime::new().unwrap();
        let refusal = |offset: u32| {
            let functions = format!(
                r#"(func (export "wreck_buffer") (result i32) (i32.const {offset}))
                (func (export "wreck_exchange") (param i32) (result i32) (i32.const 0))"#
            );
            let module = compile(&runtime, &direct("", PAGE_MEMORY, &functions));
            runtime.open(&module, Profile::Direct, &[]).err()
        };
        for offset in [0, 65473, u32::MAX] {
            assert_eq!(refusal(offset), Some(OpenError::InvalidBuffer), "{offset}");
        }
        for offset in [1, 65472] {
            assert_eq!(refusal(offset), None, "{offset}");
        }
    }
