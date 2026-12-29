    #[test]
    fn refuses_a_guest_with_other_export_names() {
        let runtime = Runtime::new().unwrap();
        let refused = |memory, names| refusal(&runtime, &named(memory, names), Profile::Direct);
        assert_eq!(refused("1 1", NAMES), None);
        // The name comes first, so an old guest with more memory reports it too.
        for (memory, names, absent) in [
            ("1 1", ["old_buffer", "old_exchange"], "wreck_buffer"),
            ("1 1", ["wreck_buffer", "old_exchange"], "wreck_exchange"),
            ("17", ["old_buffer", "old_exchange"], "wreck_buffer"),
        ] {
            let refusal = refused(memory, names);
            assert!(
                matches!(
                    &refusal,
                    Some(OpenError::Admission(AdmissionError::Exports { missing, .. }))
                        if missing.iter().any(|name| name == absent)
                ),
                "expected {absent} to be missing, got {refusal:?}"
            );
        }
    }
