    /// The guest traps on R7 with refusals already counted. Its replacement and
    /// its peer both do new work, and the count shows whose memory each one has.
    #[test]
    fn a_fresh_guest_from_the_same_module_replaces_a_faulted_one() {
        let runtime = Runtime::new().unwrap();
        let trap = format!(
            "{SEQUENCE} (then (unreachable)))
            (if (i32.eq (local.get $sequence) (i32.const 9)) (then
                (i32.store (i32.const 1024) (global.get $refusals))
                (return (i32.const 48))))
            (if {SEQUENCE}"
        );
        let module = compile(&runtime, &changed(SEQUENCE, &trap));
        // Replies with the refusal count in word 0.
        let count = |count| {
            accepted(
                "count",
                [48, 2, 7, 3, 9, 0, 0, 0, 0, 4, 1, 0],
                [count, 2, 7, 3, 9, 0, 0, 0, 0, 4, 1, 0],
            )
        };
        let peer = refuse(open(&runtime, &module), &REFUSED[0]).unwrap();
        let faulted = run(open(&runtime, &module)).err();
        let reason = Reason::Fault(Fault::Trap(Trap::UnreachableCodeReached));
        assert_eq!(faulted, Some(Failure::Case { id: "R7", reason }));
        assert_eq!(runtime.live_guests(), 1);

        let fresh = accept(open(&runtime, &module), &count(0)).unwrap();
        let fresh = accept(fresh, find("V8")).unwrap();
        let peer = accept(peer, &count(1)).unwrap();
        let peer = accept(peer, find("V8")).unwrap();
        assert_eq!(runtime.live_guests(), 2);
        drop((fresh, peer));
    }
