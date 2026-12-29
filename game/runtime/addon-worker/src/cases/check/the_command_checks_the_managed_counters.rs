    #[test]
    fn the_command_checks_the_managed_counters() {
        let test = "managed";
        // 51 ticks are the 16 accepted requests and the 35 recoveries.
        let correct = managed(51, 1, 0xffff);
        assert_eq!(command(test, "dotnet", &correct), None);
        assert_eq!(
            command(test, "dotnet", &declining(&correct)).as_deref(),
            Some(DECLINED)
        );
        for (wat, reason) in [
            (
                managed(50, 1, 0xffff),
                "wreck_managed_ticks: expected 0x33, got 0x32",
            ),
            (
                managed(51, 0, 0xffff),
                "wreck_managed_proof: expected 0x1, got 0x0",
            ),
            (
                managed(51, 1, 0x7fff),
                "wreck_managed_features: expected 0xffff, got 0x7fff",
            ),
        ] {
            assert_eq!(command(test, "dotnet", &wat).as_deref(), Some(reason));
        }
    }
