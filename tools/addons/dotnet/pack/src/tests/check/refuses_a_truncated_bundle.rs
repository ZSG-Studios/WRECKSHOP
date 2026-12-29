#[test]
fn refuses_a_truncated_bundle() {
    // Cut in the header, then in the last image with a matching size field.
    refused_bundle(&BUNDLE[..10], &sources(), "truncated");
    let mut cut = BUNDLE[..52].to_vec();
    cut[12] = 52;
    refused_bundle(&cut, &sources(), "truncated");
    refused_bundle(&BUNDLE[..52], &sources(), "size field is wrong");
}
