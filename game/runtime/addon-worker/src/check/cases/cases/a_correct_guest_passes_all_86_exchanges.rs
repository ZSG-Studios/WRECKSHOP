    #[test]
    fn a_correct_guest_passes_all_86_exchanges() {
        let runtime = Runtime::new().unwrap();
        let guest = open(&runtime, &compile(&runtime, CORRECT));
        let (_guest, passed) = run(guest).ok().unwrap();
        assert_eq!(passed.counts.accepted, 16);
        assert_eq!(passed.counts.refused, 35);
        assert_eq!(passed.counts.recovered, 35);
        assert_eq!(passed.ids, IDS);
    }
