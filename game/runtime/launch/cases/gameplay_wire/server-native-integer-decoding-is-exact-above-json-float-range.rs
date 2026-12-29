#[test]
fn native_integer_decoding_is_exact_above_json_float_range() {
    let value = 9_007_199_254_740_993u64;
    assert_eq!(decode_integer(value), value);
}
