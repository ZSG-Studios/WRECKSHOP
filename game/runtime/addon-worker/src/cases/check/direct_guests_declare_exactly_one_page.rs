    #[test]
    fn direct_guests_declare_exactly_one_page() {
        let runtime = Runtime::new().unwrap();
        for memory in ["0 1", "1", "1 2", "2 2", "17"] {
            let refusal = refusal(&runtime, &named(memory, NAMES), Profile::Direct);
            assert!(
                matches!(
                    refusal,
                    Some(OpenError::Admission(AdmissionError::Memory { .. }))
                ),
                "{memory}: {refusal:?}"
            );
        }
    }
