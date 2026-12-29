#[test]
fn host_binds_exactly_once_after_native_match() {
    for mode in [Mode::Zero, Mode::Impaired] {
        let plan = proposal(mode);
        let mut host = HostStartup::unarmed(mode);
        let mut foreign = plan.source;
        foreign.source_sequence = NonZeroU64::new(45).unwrap();
        assert!(host.bind(plan, foreign, 300, 101, |_| panic!()).is_err());
        assert!(
            host.bind(plan, plan.source, 300, 400, |_| panic!())
                .is_err()
        );
        assert!(
            host.bind(plan, plan.source, 300, 101, |_| Err("refused"))
                .is_err()
        );
        assert!(host.bound.is_none());
        let bound = host.bind(plan, plan.source, 300, 101, |_| Ok(())).unwrap();
        assert_eq!(bound.proposal(), plan);
        assert!(
            host.bind(plan, plan.source, 300, 101, |_| panic!())
                .is_err()
        );
    }
}
