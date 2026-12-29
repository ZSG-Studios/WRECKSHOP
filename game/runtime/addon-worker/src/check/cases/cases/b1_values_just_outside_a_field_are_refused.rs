    #[test]
    fn b1_values_just_outside_a_field_are_refused() {
        let runtime = Runtime::new().unwrap();
        let correct = compile(&runtime, CORRECT);
        // x 750, 9000 and -9000 with dx -1, 1 and 1.
        for id in ["V8", "V12", "V13"] {
            assert_eq!(accept(open(&runtime, &correct), find(id)).err(), None);
        }
        let broken = without(&[
            LENGTH, BYTES, VERSION, OWNER, GENERATION, SEQUENCE, X_HIGH, X_LOW, DX_HIGH, DX_LOW,
            CONTACT, RESERVED,
        ]);
        #[rustfmt::skip]
        let outside = [
            "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R10", "R11", "R13", "R14", "R16", "R19",
            "R32", "R33", "R34", "R35",
        ];
        refused_only_by_the_rule(&runtime, &outside, &broken);
    }
