    #[test]
    fn b3_the_step_counter_never_wraps() {
        let runtime = Runtime::new().unwrap();
        let guest = open(&runtime, &compile(&runtime, CORRECT));
        let guest = accept(guest, find("V15")).unwrap();
        assert_eq!(refuse(guest, find_refused("R17")).err(), None);

        // Control: without the rule, the counter goes back to zero.
        let guest = open(&runtime, &compile(&runtime, &without(&[STEPS])));
        let wrapped = accepted(
            "wrapped",
            find_refused("R17").request,
            [48, 2, 7, 3, 200, 7, MINUS_1, 750, 0, 3, 1, 0],
        );
        assert_eq!(accept(guest, &wrapped).err(), None);
    }
