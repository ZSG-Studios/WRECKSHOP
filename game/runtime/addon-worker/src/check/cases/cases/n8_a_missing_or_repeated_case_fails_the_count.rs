    #[test]
    fn n8_a_missing_or_repeated_case_fails_the_count() {
        let runtime = Runtime::new().unwrap();
        let module = compile(&runtime, CORRECT);
        let counted = |accepted: usize, refused: usize| {
            Some(Failure::Count(Counts {
                accepted,
                refused,
                recovered: refused,
            }))
        };
        let short = suite(open(&runtime, &module), &ACCEPTED[1..], REFUSED);
        assert_eq!(short.err(), counted(15, 35));
        let short = suite(open(&runtime, &module), ACCEPTED, &REFUSED[..34]);
        assert_eq!(short.err(), counted(16, 34));
        let long = ACCEPTED.iter().chain(&ACCEPTED[..1]);
        assert_eq!(
            suite(open(&runtime, &module), long, REFUSED).err(),
            counted(17, 35)
        );
    }
