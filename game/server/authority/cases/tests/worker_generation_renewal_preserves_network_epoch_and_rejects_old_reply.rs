#[test]
fn worker_generation_renewal_preserves_network_epoch_and_rejects_old_reply() {
    let (mut authority, peer) = fixture(7);
    let epoch = authority.identity(peer).unwrap().generation;
    let old = authority.prepare(peer, 9, 1, 9, 750, false).unwrap();
    authority.renew_worker_generation().unwrap();
    assert_eq!(authority.identity(peer).unwrap().generation, epoch);
    assert_eq!(
        authority
            .decide(&old, old.envelope, expected(old.record), 1, 9)
            .unwrap_err(),
        Refusal::Stale
    );
    authority.collect(2).unwrap();
    let renewed = authority.prepare(peer, 10, 1, 10, 750, false).unwrap();
    assert!(renewed.envelope.generation > old.envelope.generation);
    assert_eq!(renewed.epoch, epoch);
    assert!(
        authority
            .decide(&renewed, renewed.envelope, expected(renewed.record), 2, 10)
            .is_ok()
    );
}
