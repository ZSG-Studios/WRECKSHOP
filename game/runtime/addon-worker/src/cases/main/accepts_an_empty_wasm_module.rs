    #[test]
    fn accepts_an_empty_wasm_module() {
        assert!(validate(&b"\0asm\x01\0\0\0"[..], 8).is_ok());
    }
