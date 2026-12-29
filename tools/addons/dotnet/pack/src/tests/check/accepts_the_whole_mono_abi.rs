#[test]
fn accepts_the_whole_mono_abi() {
    image(&Module::default().bytes(), FRAMEWORK).unwrap();
}
