    /// V9 and V11 have no row. V9 differs from V6 only in its sequence, and V11
    /// stays because the worker already had it.
    #[test]
    fn accepted_cases_catch_guests_that_refuse_too_much() {
        #[rustfmt::skip]
        let extra = [
            ("V1", CAPS, "(i32.eq (local.get $caps) (i32.const 0))"),
            ("V2", CAPS, "(i32.eq (local.get $caps) (i32.const 1))"),
            ("V3", CAPS, "(i32.eq (local.get $caps) (i32.const 2))"),
            ("V4", CAPS, "(i32.eq (local.get $caps) (i32.const 3))"),
            ("V5", CAPS, "(i32.eq (local.get $caps) (i32.const 4))"),
            ("V6", CAPS, "(i32.eq (local.get $caps) (i32.const 5))"),
            ("V7", CAPS, "(i32.eq (local.get $caps) (i32.const 6))"),
            ("V8", CAPS, "(i32.eq (local.get $caps) (i32.const 7))"),
            ("V10", X_HIGH, "(i32.gt_u (local.get $x) (i32.const 9000))"),
            ("V12", X_HIGH, "(i32.ge_s (local.get $x) (i32.const 9000))"),
            ("V13", X_LOW, "(i32.le_s (local.get $x) (i32.const -9000))"),
            ("V14", HITS, "(i32.ge_u (local.get $hits) (local.get $steps))"),
            ("V15", STEPS, "(i32.ge_u (local.get $steps) (i32.const -2))"),
            ("V16", OWNER, "(i32.le_s (local.get $owner) (i32.const 0))"),
        ];
        let runtime = Runtime::new().unwrap();
        for (id, rule, wrong) in extra {
            let wat = changed(rule, &format!("(i32.or {rule} {wrong})"));
            let reason = Reason::Declined;
            assert_eq!(failure(&runtime, &wat), Failure::Case { id, reason });
        }
    }
