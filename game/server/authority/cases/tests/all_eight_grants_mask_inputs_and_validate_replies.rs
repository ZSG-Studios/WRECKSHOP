#[test]
fn all_eight_grants_mask_inputs_and_validate_replies() {
    for mask in 0..8 {
        let (mut a, p) = fixture(mask);
        let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
        assert_eq!(request.record[6], if mask & 2 != 0 { 750 } else { 0 });
        assert_eq!(request.record[7], if mask & 1 != 0 { u32::MAX } else { 0 });
        assert_eq!(request.record[8], u32::from(mask & 4 != 0));
        let result = a
            .decide(&request, request.envelope, expected(request.record), 1, 1)
            .unwrap();
        assert_eq!(result.steps, 5);
        assert_eq!(result.hits, 1 + u32::from(mask & 4 != 0));
    }
}
