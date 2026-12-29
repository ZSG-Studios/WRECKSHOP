    #[test]
    fn n7_a_wrong_return_length_ends_the_guest() {
        let runtime = Runtime::new().unwrap();
        for length in [47, 49] {
            let wat = changed(END, &format!("(return (i32.const {length}))"));
            let reason = Reason::Fault(Fault::BadLength(length));
            assert_eq!(failure(&runtime, &wat), Failure::Case { id: "V1", reason });
            assert_eq!(runtime.live_guests(), 0);
        }
    }
