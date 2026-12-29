    #[test]
    fn a_refusal_that_moves_private_state_fails_the_next_reply() {
        let runtime = Runtime::new().unwrap();
        let wat = changed(
            "(i32.add (local.get $steps) (i32.const 1))",
            "(i32.add (i32.add (local.get $steps) (i32.const 1)) (global.get $refusals))",
        );
        let reason = Reason::WrongReply([48, 2, 7, 3, 107, 7, MINUS_1, 750, 6, 2, 1, 0]);
        assert_eq!(
            failure(&runtime, &wat),
            Failure::Recovery {
                after: "R1",
                reason
            }
        );
    }
