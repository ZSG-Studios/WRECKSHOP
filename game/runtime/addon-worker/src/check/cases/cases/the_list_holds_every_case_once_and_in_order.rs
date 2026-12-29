    #[test]
    fn the_list_holds_every_case_once_and_in_order() {
        let accepted = ACCEPTED.iter().map(|case| case.id);
        let refused = REFUSED.iter().map(|case| case.id);
        assert!(accepted.chain(refused).eq(IDS));
        assert_eq!(find("V8").request, RECOVERY.request);
        assert_eq!(find("V8").reply, RECOVERY.reply);
    }
