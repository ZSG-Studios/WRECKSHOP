    #[test]
    fn each_refusal_is_one_word_away_from_an_accepted_request() {
        // The base of R1 to R19 except R8. No accepted case holds it.
        #[rustfmt::skip]
        let base = accepted(
            "base",
            [48, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0],
            [48, 2, 7, 3, 200, 7, MINUS_1, 750, 16, 3, 1, 0],
        );
        let runtime = Runtime::new().unwrap();
        let guest = open(&runtime, &compile(&runtime, CORRECT));
        assert_eq!(accept(guest, &base).err(), None);

        #[rustfmt::skip]
        let twins = [
            "V1", "V1", "V1", "V2", "V2", "V3", "V3", "V4", "V5", "V5", "V6", "V7", "V8", "V8", "V8", "V8",
        ];
        assert_eq!(REFUSED.len(), 19 + twins.len());
        for (index, case) in REFUSED.iter().enumerate() {
            let twin = match index.checked_sub(19) {
                None if case.id == "R8" => find("V1"),
                None => &base,
                Some(index) => find(twins[index]),
            };
            let words = (0..12)
                .filter(|&word| case.request[word] != twin.request[word])
                .count();
            let differences = words + usize::from(case.length != 48);
            assert_eq!(differences, 1, "{}", case.id);
        }
    }
