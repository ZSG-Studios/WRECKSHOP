#[test]
fn leave_record_is_bound_to_its_join() {
    let peer = Entity::PLACEHOLDER;
    let mut timing = cache();
    // Another connection attempt is not this join's disconnect packet.
    timing.leave(peer, 2, id());
    assert!(!timing.take_leave(peer, id()));
    timing.leave(peer, 1, id());
    let newer = Admitted {
        generation: 2,
        ..id()
    };
    assert!(!timing.take_leave(peer, newer));
    // A clock gap discards timeout proof, never a received packet.
    timing.invalidate();
    assert!(timing.take_leave(peer, id()));
    assert!(!timing.take_leave(peer, id()));
    // A later update without a fixed tick brings an empty batch.
    let batch = [LeaveObserved {
        entity: peer,
        client_id: 1,
    }];
    timing.keep_leaves(&batch, |_| Some(id()));
    timing.keep_leaves(&[], |_| Some(id()));
    assert!(timing.take_leave(peer, id()));
    // A join that authority no longer holds drops its record.
    timing.keep_leaves(&batch, |_| Some(id()));
    timing.keep_leaves(&[], |_| None);
    assert!(!timing.take_leave(peer, id()));
}
