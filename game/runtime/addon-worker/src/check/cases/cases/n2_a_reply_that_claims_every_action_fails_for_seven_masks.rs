    #[test]
    fn n2_a_reply_that_claims_every_action_fails_for_seven_masks() {
        let runtime = Runtime::new().unwrap();
        let claim = "(i32.store (i32.const 1044) (i32.const 7))";
        let module = compile(&runtime, &changed(END, claim));
        for case in &ACCEPTED[..7] {
            let mut reply = case.reply;
            reply[5] = 7;
            assert_eq!(
                accept(open(&runtime, &module), case).err(),
                Some(Reason::WrongReply(reply)),
                "{}",
                case.id
            );
        }
        assert_eq!(accept(open(&runtime, &module), find("V8")).err(), None);
    }
