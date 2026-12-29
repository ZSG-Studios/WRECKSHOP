    /// For each refusal, a guest with one gap that no other case notices.
    #[test]
    fn each_refusal_catches_a_gap_that_no_other_case_catches() {
        #[rustfmt::skip]
        let gaps = [
            ("R1", BYTES, "(i32.lt_u (local.get $bytes) (i32.const 48))"),
            ("R2", BYTES, "(i32.gt_u (local.get $bytes) (i32.const 48))"),
            ("R3", VERSION, "(i32.lt_u (local.get $version) (i32.const 2))"),
            ("R4", VERSION, "(i32.gt_u (local.get $version) (i32.const 2))"),
            ("R5", OWNER, OWNER),
            ("R6", GENERATION, GENERATION),
            ("R7", SEQUENCE, SEQUENCE),
            ("R8", CAPS, "(i32.eq (local.get $caps) (i32.const 8))"),
            ("R9", CAPS, "(i32.lt_s (local.get $caps) (i32.const 0))"),
            ("R10", X_HIGH, X_HIGH),
            ("R11", X_LOW, "(i32.eq (local.get $x) (i32.const -9001))"),
            ("R12", X_LOW, "(i32.eq (local.get $x) (i32.const 0x80000000))"),
            ("R13", DX_HIGH, DX_HIGH),
            ("R14", DX_LOW, "(i32.eq (local.get $dx) (i32.const -2))"),
            ("R15", DX_LOW, "(i32.eq (local.get $dx) (i32.const 0x80000000))"),
            ("R16", CONTACT, CONTACT),
            ("R17", STEPS, STEPS),
            ("R18", HITS, HITS),
            ("R19", RESERVED, RESERVED),
            ("R20", MOVE_GRANT, "(i32.eq (local.get $caps) (i32.const 0))"),
            ("R21", READ_GRANT, "(i32.eq (local.get $caps) (i32.const 0))"),
            ("R22", CONTACT_GRANT, "(i32.eq (local.get $caps) (i32.const 0))"),
            ("R23", READ_GRANT, "(i32.eq (local.get $caps) (i32.const 1))"),
            ("R24", CONTACT_GRANT, "(i32.eq (local.get $caps) (i32.const 1))"),
            ("R25", MOVE_GRANT, "(i32.eq (local.get $caps) (i32.const 2))"),
            ("R26", CONTACT_GRANT, "(i32.eq (local.get $caps) (i32.const 2))"),
            ("R27", CONTACT_GRANT, "(i32.eq (local.get $caps) (i32.const 3))"),
            ("R28", MOVE_GRANT, "(i32.eq (local.get $caps) (i32.const 4))"),
            ("R29", READ_GRANT, "(i32.eq (local.get $caps) (i32.const 4))"),
            ("R30", READ_GRANT, "(i32.eq (local.get $caps) (i32.const 5))"),
            ("R31", MOVE_GRANT, "(i32.eq (local.get $caps) (i32.const 6))"),
            ("R32", LENGTH, "(i32.eqz (local.get $length))"),
            ("R33", LENGTH, "(i32.eq (local.get $length) (i32.const 47))"),
            ("R34", LENGTH, "(i32.eq (local.get $length) (i32.const 49))"),
            ("R35", LENGTH, "(i32.lt_s (local.get $length) (i32.const 0))"),
        ];
        assert!(gaps.iter().map(|gap| gap.0).eq(IDS[16..].iter().copied()));
        let runtime = Runtime::new().unwrap();
        for (id, rule, gap) in gaps {
            let wat = changed(rule, &format!("(i32.and {rule} (i32.eqz {gap}))"));
            let module = compile(&runtime, &wat);
            let reason = Reason::Accepted;
            assert_eq!(
                run(open(&runtime, &module)).err(),
                Some(Failure::Case { id, reason })
            );
            let others = REFUSED.iter().filter(|case| case.id != id);
            assert_eq!(
                suite(open(&runtime, &module), ACCEPTED, others).err(),
                Some(Failure::Count(Counts {
                    accepted: 16,
                    refused: 34,
                    recovered: 34
                })),
                "{id}"
            );
        }
    }
