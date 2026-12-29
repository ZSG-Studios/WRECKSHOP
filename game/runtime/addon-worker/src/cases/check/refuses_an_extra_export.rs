    /// Every required export is present, so only the extra one can refuse it.
    #[test]
    fn refuses_an_extra_export() {
        let runtime = Runtime::new().unwrap();
        let extra = with_exports(r#"(func (export "other_buffer"))"#);
        match refusal(&runtime, &extra, Profile::Direct) {
            Some(OpenError::Admission(AdmissionError::Exports {
                missing,
                unexpected,
            })) => {
                assert!(missing.is_empty());
                assert_eq!(unexpected, ["other_buffer"]);
            }
            other => panic!("expected the extra export to be refused, got {other:?}"),
        }
    }
