    /// The guest holds raw bytes and never decodes a word, so a host that reads
    /// and writes in the wrong order cannot agree with itself.
    #[test]
    fn records_have_the_exact_little_endian_bytes() {
        let rows = [
            (
                "V9",
                concat!(
                    r"\30\00\00\00\02\00\00\00\07\00\00\00\03\00\00\00\0b\00\00\00\05\00\00\00",
                    r"\00\00\00\00\ff\ff\ff\ff\01\00\00\00\04\00\00\00\01\00\00\00\00\00\00\00"
                ),
                concat!(
                    r"\30\00\00\00\02\00\00\00\07\00\00\00\03\00\00\00\0b\00\00\00\05\00\00\00",
                    r"\ff\ff\ff\ff\00\00\00\00\05\00\00\00\02\00\00\00\01\00\00\00\00\00\00\00"
                ),
            ),
            (
                "V10",
                concat!(
                    r"\30\00\00\00\02\00\00\00\11\00\00\00\03\00\00\00\29\00\00\00\07\00\00\00",
                    r"\c0\fe\ff\ff\ff\ff\ff\ff\01\00\00\00\0f\00\00\00\02\00\00\00\00\00\00\00"
                ),
                concat!(
                    r"\30\00\00\00\02\00\00\00\11\00\00\00\03\00\00\00\29\00\00\00\07\00\00\00",
                    r"\ff\ff\ff\ff\c0\fe\ff\ff\10\00\00\00\03\00\00\00\01\00\00\00\00\00\00\00"
                ),
            ),
            (
                "V12",
                concat!(
                    r"\30\00\00\00\02\00\00\00\11\00\00\00\03\00\00\00\2b\00\00\00\03\00\00\00",
                    r"\28\23\00\00\01\00\00\00\00\00\00\00\11\00\00\00\03\00\00\00\00\00\00\00"
                ),
                concat!(
                    r"\30\00\00\00\02\00\00\00\11\00\00\00\03\00\00\00\2b\00\00\00\03\00\00\00",
                    r"\01\00\00\00\28\23\00\00\12\00\00\00\03\00\00\00\00\00\00\00\00\00\00\00"
                ),
            ),
        ];
        let runtime = Runtime::new().unwrap();
        for (id, request, reply) in rows {
            let wat = format!(
                r#"(module
                (memory (export "memory") 1 1)
                (data (i32.const 2048) "{request}")
                (data (i32.const 3072) "{reply}")
                (func (export "wreck_buffer") (result i32) (i32.const 1024))
                (func (export "wreck_exchange") (param i32) (result i32)
                    (local $at i32)
                    (loop $next
                        (if (i32.ne
                                (i32.load8_u offset=1024 (local.get $at))
                                (i32.load8_u offset=2048 (local.get $at)))
                            (then (return (i32.const 0))))
                        (local.set $at (i32.add (local.get $at) (i32.const 1)))
                        (br_if $next (i32.lt_u (local.get $at) (i32.const 48))))
                    (memory.copy (i32.const 1024) (i32.const 3072) (i32.const 48))
                    (i32.const 48)))"#
            );
            let guest = open(&runtime, &compile(&runtime, &wat));
            assert_eq!(accept(guest, find(id)).err(), None, "{id}");
            // Control: the same guest declines any other request.
            let guest = open(&runtime, &compile(&runtime, &wat));
            assert_eq!(
                accept(guest, find("V16")).err(),
                Some(Reason::Declined),
                "{id}"
            );
        }
    }
