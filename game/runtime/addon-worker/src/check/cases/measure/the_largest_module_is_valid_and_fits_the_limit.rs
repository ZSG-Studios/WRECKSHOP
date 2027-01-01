#[test]
fn the_largest_module_is_valid_and_fits_the_limit() {
    // One function takes about 63,000 bytes, so this holds a few of them.
    let limit = 300_000;
    let module = largest_module(limit);
    assert!((limit - 70_000..=limit).contains(&module.len()), "{}", module.len());
    Runtime::new().unwrap().compile(&module).unwrap();
}
