    #[test]
    fn rejects_invalid_or_oversized_input() {
        assert!(validate(&b"bad"[..], 8).is_err());
        assert!(validate(&b"\0asm\x01\0\0\0"[..], 7).is_err());
    }
