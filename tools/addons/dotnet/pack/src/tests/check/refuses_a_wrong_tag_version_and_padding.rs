#[test]
fn refuses_a_wrong_tag_version_and_padding() {
    for (at, reason) in [
        (0, "wrong tag"),
        (4, "unknown bundle version"),
        (29, "nonzero padding"),
    ] {
        let mut bytes = BUNDLE.to_vec();
        bytes[at] = 9;
        refused_bundle(&bytes, &sources(), reason);
    }
}
