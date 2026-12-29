#[test]
fn refuses_an_oversized_bundle() {
    refused_bundle(&vec![0; BUNDLE_LIMIT + 1], &sources(), "exceeds");
}
