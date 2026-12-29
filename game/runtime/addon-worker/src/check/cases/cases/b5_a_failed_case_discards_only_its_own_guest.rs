    #[test]
    fn b5_a_failed_case_discards_only_its_own_guest() {
        let runtime = Runtime::new().unwrap();
        let mut peer = open(&runtime, &compile(&runtime, CORRECT));
        let touch = "(func $refuse (result i32) (i32.store8 (i32.const 1024) (i32.const 1))";
        for (wat, id) in [
            (changed(END, "(return (i32.const 47))"), "V1"),
            (changed(END, "(return (i32.const 49))"), "V1"),
            (
                changed(END, "(i32.store (i32.const 1068) (i32.const 1))"),
                "V1",
            ),
            (changed("(func $refuse (result i32)", touch), "R1"),
        ] {
            let failed = failure(&runtime, &wat);
            assert!(
                matches!(failed, Failure::Case { id: at, .. } if at == id),
                "{failed}"
            );
            assert_eq!(runtime.live_guests(), 1, "{failed}");
            peer = accept(peer, find("V8")).unwrap();
        }
    }
