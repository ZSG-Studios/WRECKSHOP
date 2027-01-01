#[test]
fn ordinary_native_modes_do_not_consume_selected_metadata() {
    for mode in ["run","live","control","live-replacement"] {
        assert!(selected(mode,Path::new("unused"),&[]).unwrap().is_none());
    }
    assert!(selected("steady-initial-v1:OriginalSteadyLeft:31:31:B:1:33",
        Path::new("unused"),&[]).is_err());
}
