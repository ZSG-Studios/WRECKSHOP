    #[test]
    fn b6_module_input_stops_one_byte_past_64_mib() {
        let read = |size| crate::read_limited(io::repeat(0).take(size), crate::MAX_INPUT_BYTES);
        assert_eq!(read(67_108_864).unwrap().len(), 67_108_864);
        let error = read(67_108_865).unwrap_err();
        assert_eq!(error.to_string(), "input exceeds size limit");
    }
