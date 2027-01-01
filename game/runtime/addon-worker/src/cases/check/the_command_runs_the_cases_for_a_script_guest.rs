    #[test]
    fn the_command_runs_the_cases_for_a_script_guest() {
        let test = "script";
        let guest = with_exports(SCRIPT);
        assert_eq!(command(test, "luau", &guest), None);
        assert_eq!(
            command(test, "luau", &declining(&guest)).as_deref(),
            Some(DECLINED)
        );

        // Setup failures unwind before the command can return a verdict.
        let folder = FixtureDirectory::create(test);
        let root = folder.0.clone();
        fs::write(root.join("payload"), b"x").unwrap();
        let failure = std::panic::catch_unwind(move || {
            let _folder = folder;
            std::panic::panic_any("fixture setup failed");
        })
        .expect_err("setup failure must propagate");
        assert_eq!(failure.downcast_ref::<&str>(), Some(&"fixture setup failed"));
        assert!(!root.try_exists().unwrap(), "setup failure left {root:?}");
    }
