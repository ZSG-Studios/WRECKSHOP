#[test]
fn refuses_wrong_memory_limits() {
    // No maximum, a 512-page maximum and no initial page.
    for memory in [vec![0, 2], vec![1, 2, 0x80, 0x04], vec![1, 0, 0x80, 0x08]] {
        let reason = if memory[1] == 0 {
            "missing initial memory"
        } else {
            "at most 1024 pages"
        };
        let module = Module {
            memory,
            ..Module::default()
        };
        refused(&module.bytes(), reason);
    }
}
