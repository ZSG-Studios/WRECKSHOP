    #[test]
    fn n4_a_guest_that_accepts_everything_fails() {
        let runtime = Runtime::new().unwrap();
        let wat = CORRECT.replace("(then (return (call $refuse)))", "(then)");
        let reason = Reason::Accepted;
        assert_eq!(failure(&runtime, &wat), Failure::Case { id: "R1", reason });
    }
