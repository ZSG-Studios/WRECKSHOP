    #[test]
    fn a2_an_input_without_its_grant_is_refused() {
        // Each refusal, and the accepted case where the same input is granted.
        #[rustfmt::skip]
        let granted = [
            ("R20", "V2"), ("R21", "V3"), ("R22", "V5"), ("R23", "V4"), ("R24", "V6"), ("R25", "V4"),
            ("R26", "V7"), ("R27", "V8"), ("R28", "V6"), ("R29", "V7"), ("R30", "V8"), ("R31", "V8"),
        ];
        for (refused, twin) in granted {
            let mut request = find_refused(refused).request;
            let twin = find(twin).request;
            assert_eq!((request[5] ^ twin[5]).count_ones(), 1, "{refused}");
            request[4] = twin[4];
            request[5] = twin[5];
            assert_eq!(request, twin, "{refused}");
        }
        let runtime = Runtime::new().unwrap();
        let broken = without(&[MOVE_GRANT, READ_GRANT, CONTACT_GRANT]);
        refused_only_by_the_rule(&runtime, &granted.map(|pair| pair.0), &broken);
    }
