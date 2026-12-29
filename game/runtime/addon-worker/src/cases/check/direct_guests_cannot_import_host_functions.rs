    #[test]
    fn direct_guests_cannot_import_host_functions() {
        let runtime = Runtime::new().unwrap();
        let wat = r#"(module
            (import "wasi_snapshot_preview1" "fd_close" (func (param i32) (result i32))))"#;
        assert_eq!(
            refusal(&runtime, wat, Profile::Direct),
            Some(OpenError::Admission(AdmissionError::Import(
                "wasi_snapshot_preview1.fd_close".to_owned()
            )))
        );
        assert!(imports_admitted(refusal(&runtime, wat, Profile::Luau)));
    }
