    #[test]
    fn the_command_runs_the_cases_for_a_direct_guest() {
        let test = "direct";
        assert_eq!(command(test, "direct", CORRECT), None);
        assert_eq!(
            command(test, "direct", &declining(CORRECT)).as_deref(),
            Some(DECLINED)
        );
    }
