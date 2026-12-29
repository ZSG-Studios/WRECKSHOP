/// The interpreters declare no maximum here, so only the store limit stops
/// their growth. Luau has 4 MiB, which is 64 pages.
#[test]
fn d2_luau_memory_grows_to_its_limit_and_no_further() {
    let runtime = Runtime::new().unwrap();
    // The load succeeds only if growing from one page gives the expected answer.
    let grows = |pages: u32, answer: i32| {
        let load = format!("(i32.eq (memory.grow (i32.const {pages})) (i32.const {answer}))");
        script_refusal(&runtime, &script("", &load))
    };
    assert_eq!(grows(63, 1), None);
    assert_eq!(grows(64, -1), None);
}
