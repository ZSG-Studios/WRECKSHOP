    #[test]
    fn n5_a_guest_that_declines_everything_fails() {
        let runtime = Runtime::new().unwrap();
        let wat = direct("", PAGE_MEMORY, DIRECT_FUNCTIONS);
        let reason = Reason::Declined;
        assert_eq!(failure(&runtime, &wat), Failure::Case { id: "V1", reason });
    }
