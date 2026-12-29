    #[test]
    fn a3_an_unknown_permission_bit_is_refused() {
        let runtime = Runtime::new().unwrap();
        refused_only_by_the_rule(&runtime, &["R8", "R9"], &without(&[CAPS]));
    }
