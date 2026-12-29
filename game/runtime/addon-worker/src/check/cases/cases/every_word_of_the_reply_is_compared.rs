    #[test]
    fn every_word_of_the_reply_is_compared() {
        let runtime = Runtime::new().unwrap();
        for word in 0..12 {
            let at = 1024 + 4 * word;
            let flip = format!(
                "(i32.store (i32.const {at}) (i32.xor (i32.load (i32.const {at})) (i32.const 1)))"
            );
            let mut reply = [48, 2, 7, 3, 100, 0, 0, 0, 5, 1, 0, 0];
            reply[word] ^= 1;
            let reason = Reason::WrongReply(reply);
            assert_eq!(
                failure(&runtime, &changed(END, &flip)),
                Failure::Case { id: "V1", reason }
            );
        }
    }
