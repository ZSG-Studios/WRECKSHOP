    /// The host compares the bytes. This shows that it looks at all 64.
    #[test]
    fn b2_a_refusal_leaves_every_byte_unchanged() {
        let runtime = Runtime::new().unwrap();
        let correct = compile(&runtime, CORRECT);
        for case in REFUSED {
            assert_eq!(refuse(open(&runtime, &correct), case).err(), None);
        }
        for at in 1024..1088 {
            let touch = format!(
                "(func $refuse (result i32)
                (i32.store8 (i32.const {at}) (i32.xor (i32.load8_u (i32.const {at})) (i32.const 1)))"
            );
            let module = compile(&runtime, &changed("(func $refuse (result i32)", &touch));
            assert_eq!(
                refuse(open(&runtime, &module), find_refused("R3")).err(),
                Some(Reason::Fault(Fault::AlteredRequest)),
                "{at}"
            );
        }
    }
