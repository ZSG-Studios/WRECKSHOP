    #[test]
    fn a1_each_mask_gets_its_own_reply() {
        let runtime = Runtime::new().unwrap();
        let correct = compile(&runtime, CORRECT);
        // The host sends zero for a position the guest may not read. A guest
        // that answers with the real one learned it elsewhere.
        let leak = "(i32.store (i32.const 1052) (i32.const 750))";
        let leaking = compile(&runtime, &changed(END, leak));
        for (mask, case) in (0..8).zip(ACCEPTED) {
            assert_eq!(case.request[5], mask);
            assert_eq!(accept(open(&runtime, &correct), case).err(), None);
            let hidden = (mask & 2 == 0).then(|| {
                let mut reply = case.reply;
                reply[7] = 750;
                Reason::WrongReply(reply)
            });
            assert_eq!(accept(open(&runtime, &leaking), case).err(), hidden);
        }
    }
