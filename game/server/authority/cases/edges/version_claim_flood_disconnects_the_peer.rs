#[test]
fn version_claim_flood_disconnects_the_peer() {
    let mut host = Host::new();
    let peer = host.link(7, 9);
    let mut claims = host.world.resource_mut::<Messages<ReceivedVersion>>();
    for _ in 0..=PEER_CLAIMS {
        claims.write(ReceivedVersion {
            peer,
            schema: 1,
            digest: [1; 32],
        });
    }
    host.world.run_system_once(versions).unwrap();
    assert_eq!(host.dropped(), [peer]);
    assert!(host.world.get::<ProtocolApproval>(peer).is_none());
}
