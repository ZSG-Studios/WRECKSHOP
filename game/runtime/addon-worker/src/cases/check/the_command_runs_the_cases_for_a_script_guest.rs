    #[test]
    fn the_command_runs_the_cases_for_a_script_guest() {
        let test = "script";
        let guest = with_exports(SCRIPT);
        assert_eq!(command(test, "luau", &guest), None);
        assert_eq!(
            command(test, "luau", &declining(&guest)).as_deref(),
            Some(DECLINED)
        );
    }
