#[test]
fn fixed_original_variants_and_default() {
    for role in [Role::A,Role::B] {
        let n=Nomination{run:31,role};
        assert_eq!(Nomination::parse(&n.mode()),Ok(Some(n)));
        let d=Delivery{nomination:n,pid:7,created:8,supervisor:9,native_capture:"a".repeat(32)};
        assert_eq!(Delivery::parse(&d.encode()),Ok(d));
    }
    assert_eq!(Nomination::parse("live"),Ok(None));
}
