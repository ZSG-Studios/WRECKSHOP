    #[test]
    fn separate_stores_do_not_share_memory_or_fuel() {
        let runtime = Runtime::new().unwrap();
        let module = compile(&runtime, GUEST);
        let a = accept(open(&runtime, &module), 3, 1);
        let a = accept(a, 3, 2);
        let b = accept(open(&runtime, &module), 3, 1);
        assert_eq!(fault(a, 2), Fault::Trap(Trap::OutOfFuel));
        accept(b, 3, 2);
    }
