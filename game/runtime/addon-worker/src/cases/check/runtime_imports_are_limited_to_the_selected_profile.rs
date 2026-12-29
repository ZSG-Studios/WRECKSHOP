    #[test]
    fn runtime_imports_are_limited_to_the_selected_profile() {
        let runtime = Runtime::new().unwrap();
        let wat = r#"(module
            (import "wasi_snapshot_preview1" "environ_get" (func (param i32 i32) (result i32))))"#;
        assert!(imports_refused(
            refusal(&runtime, wat, Profile::Luau),
            "environ_get"
        ));
        assert!(imports_admitted(refusal(&runtime, wat, Profile::Dotnet)));
        let other = r#"(module (import "env" "other" (func)))"#;
        assert!(imports_refused(
            refusal(&runtime, other, Profile::Dotnet),
            "other"
        ));
    }
