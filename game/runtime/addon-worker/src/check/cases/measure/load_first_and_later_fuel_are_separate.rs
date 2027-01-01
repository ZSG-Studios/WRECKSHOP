#[test]
fn load_first_and_later_fuel_are_separate() {
    // The correct guest with a long start function and a long first exchange.
    let start = r#"(global $warm (mut i32) (i32.const 0))
        (func $work (param $n i32)
            (loop $again
                (local.set $n (i32.sub (local.get $n) (i32.const 1)))
                (br_if $again (local.get $n))))
        (func $init (call $work (i32.const 20000)))
        (start $init)
        (func (export "wreck_buffer")"#;
    let first = r#"(if (i32.eqz (global.get $warm)) (then
                (global.set $warm (i32.const 1))
                (call $work (i32.const 40000))))
            (local.set $bytes"#;
    let guest = CORRECT
        .replacen(r#"(func (export "wreck_buffer")"#, start, 1)
        .replacen("(local.set $bytes", first, 1);

    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, &guest);
    let used = fuel(&runtime, &module, Profile::Direct, &[]).unwrap();
    // Each turn of the loop costs at least one fuel for each of its operators.
    assert_eq!(used.load.name, "instantiate");
    assert!(used.load.fuel > 60_000, "{used:?}");
    assert!(used.first > 2 * used.load.fuel - 10_000, "{used:?}");
    assert!((1..10_000).contains(&used.later), "{used:?}");
    assert_ne!(used.later_case, "none");

    // Fuel does not depend on the machine, so a second guest uses the same.
    assert_eq!(fuel(&runtime, &module, Profile::Direct, &[]).unwrap(), used);
}
