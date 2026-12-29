/// The same pair for C#, whose 64 MiB is 1,024 pages. A small module stands in
/// for the managed guest.
#[test]
fn d2_csharp_memory_grows_to_its_limit_and_no_further() {
    let runtime = Runtime::new().unwrap();
    let grows = |pages: u32, answer: i32| {
        let wat = format!(
            r#"(module
            (memory (export "memory") 1)
            (func (export "_initialize"))
            (func (export "wreck_managed_alloc") (param i32) (result i32) i32.const 1024)
            (func (export "wreck_managed_load") (param i32) (result i32)
                (i32.eq (memory.grow (i32.const {pages})) (i32.const {answer})))
            (func (export "wreck_buffer") (result i32) i32.const 1024)
            (func (export "wreck_exchange") (param i32) (result i32) i32.const 0)
            (func (export "wreck_managed_proof") (result i32) i32.const 0)
            (func (export "wreck_managed_features") (result i32) i32.const 0)
            (func (export "wreck_managed_ticks") (result i32) i32.const 0))"#
        );
        runtime
            .open(&compile(&runtime, &wat), Profile::Dotnet, b"x")
            .err()
    };
    assert_eq!(grows(1023, 1), None);
    assert_eq!(grows(1024, -1), None);
}
