    #[test]
    fn n6_a_refusal_that_changes_one_byte_ends_the_guest() {
        let runtime = Runtime::new().unwrap();
        for at in [1024, 1071, 1072, 1087] {
            let touch = format!(
                "(func $refuse (result i32)
                (i32.store8 (i32.const {at}) (i32.xor (i32.load8_u (i32.const {at})) (i32.const 1)))"
            );
            let reason = Reason::Fault(Fault::AlteredRequest);
            assert_eq!(
                failure(&runtime, &changed("(func $refuse (result i32)", &touch)),
                Failure::Case { id: "R1", reason },
                "{at}"
            );
            assert_eq!(runtime.live_guests(), 0);
        }
    }
