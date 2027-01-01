#[test]
fn crossed_invalid_and_trailing_fields_refuse() {
    for mode in ["steady-initial-v1:OriginalSteadyLeft:31:31:B:1:33",
        "steady-initial-v1:OriginalSteadyLeft:31:32:A:1:33",
        "steady-initial-v1:OriginalSteadyLeft:31:31:A:2:33",
        "steady-initial-v1:OriginalSteadyLeft:31:31:A:1:34",
        "steady-initial-v1:OriginalSteadyLeft:031:31:A:1:33",
        "steady-initial-v1:OriginalSteadyLeft:0:0:A:1:2",
        "steady-initial-v1:OriginalSteadyLeft:268435457:268435457:A:1:268435459",
        "steady-initial-v1:OriginalSteadyLeft:31:31:A:1:33:extra"] {
        assert!(Nomination::parse(mode).is_err());
    }
    let d=Delivery{nomination:Nomination{run:31,role:Role::A},pid:7,created:8,supervisor:9,native_capture:"a".repeat(32)};
    assert!(Delivery::parse(&d.encode().replace("|7|8|", "|0|8|")).is_err());
    assert!(Delivery::parse(&(d.encode()+"extra")).is_err());
    assert!(Delivery::parse(&"x".repeat(LIMIT+1)).is_err());
}
