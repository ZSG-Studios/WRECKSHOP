    #[test]
    fn n1_a_reply_in_request_order_fails() {
        let runtime = Runtime::new().unwrap();
        let undo = "(i32.store (i32.const 1048) (local.get $x))
            (i32.store (i32.const 1052) (local.get $dx))";
        let guest = open(&runtime, &compile(&runtime, &changed(END, undo)));
        assert_eq!(
            accept(guest, find("V8")).err(),
            Some(Reason::WrongReply([
                48, 2, 7, 3, 107, 7, 750, MINUS_1, 5, 2, 1, 0
            ]))
        );
    }
