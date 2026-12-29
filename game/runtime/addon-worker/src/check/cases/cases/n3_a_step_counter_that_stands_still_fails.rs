    #[test]
    fn n3_a_step_counter_that_stands_still_fails() {
        let runtime = Runtime::new().unwrap();
        let wat = changed(
            "(i32.add (local.get $steps) (i32.const 1))",
            "(local.get $steps)",
        );
        let reason = Reason::WrongReply([48, 2, 7, 3, 100, 0, 0, 0, 4, 1, 0, 0]);
        assert_eq!(failure(&runtime, &wat), Failure::Case { id: "V1", reason });
    }
