use super::*;
fn auth(player: u64, attempt: u64) -> [u8; USER_DATA_BYTES] {
    let mut data = [0; USER_DATA_BYTES];
    data[..8].copy_from_slice(b"WRECKS01");
    data[8..16].copy_from_slice(&player.to_le_bytes());
    data[16..24].copy_from_slice(&attempt.to_le_bytes());
    data
}
fn fixture(mask: u32) -> (Authority, Entity) {
    let mut a = Authority::new(SessionPolicy(mask));
    let peer = Entity::PLACEHOLDER;
    a.admit(peer, 9, &auth(7, 9)).unwrap();
    a.collect(1).unwrap();
    a.observe_pose(750).unwrap();
    a.owner = Some(7);
    a.intents.insert(7, -1);
    a.players.get_mut(&7).unwrap().steps = 4;
    a.players.get_mut(&7).unwrap().hits = 1;
    (a, peer)
}
fn expected(r: Record) -> Record {
    [
        48,
        2,
        r[2],
        r[3],
        r[4],
        r[5],
        r[7],
        r[6],
        r[9] + 1,
        r[10] + r[8],
        r[8],
        0,
    ]
}
include!("cases/tests/all_eight_grants_mask_inputs_and_validate_replies.rs");
include!("cases/tests/mask_five_matches_independent_v9_wire_positions.rs");
include!("cases/tests/every_bad_reply_word_is_atomic.rs");
include!("cases/tests/duplicate_commit_and_second_prepare_do_not_repeat_movement.rs");
include!("cases/tests/revocation_between_prepare_and_decide_discards_reply.rs");
include!("cases/tests/late_reply_and_worker_restart_do_not_commit.rs");
include!("cases/tests/grants_missing_denied_unknown_refused_addition_waits_for_collect.rs");
include!("cases/tests/input_window_delivery_and_changed_duplicates_refuse.rs");
include!("cases/tests/control_is_stable_order_and_missing_movement_is_neutral.rs");
include!("cases/tests/bounded_queue_and_counter_overflow_fail_closed.rs");
include!("cases/tests/disconnect_invalidates_pending_and_control.rs");

include!("cases/tests/package_request_is_a_ceiling_on_policy_restoration.rs");
include!("cases/tests/wrong_reply_envelope_cannot_cancel_valid_pending_work.rs");
include!("cases/tests/rejoin_preserves_player_and_retires_old_input_epoch.rs");

include!("cases/tests/protocol_approval_requires_matching_nonzero_identity_and_schema.rs");
include!("cases/tests/ordinary_host_refuses_a_trial_schema.rs");

include!("cases/tests/installer_never_infers_package_requests_from_policy.rs");

include!("cases/tests/duplicate_still_requires_the_declared_delivery_channel.rs");

include!("cases/tests/worker_generation_renewal_preserves_network_epoch_and_rejects_old_reply.rs");

include!("cases/tests/staged_motion_and_counter_plan_rejects_second_part_without_partial_commit.rs");
include!("cases/tests/input_settlement_examples_match_independent_ticks.rs");

include!("cases/tests/different_player_admission_preserves_existing_owner.rs");
include!("cases/tests/replacement_generation_overflow_preserves_current_admission.rs");
include!("cases/tests/contact_denial_slots_name_each_admitted_player.rs");

include!("cases/tests/competing_control_uses_sequence_before_player_in_both_arrival_orders.rs");

include!("cases/tests/neutral_worker_exchange_preserves_revision_but_advances_validated_counters.rs");

include!("cases/tests/physics_pose_reconciliation_counts_each_validated_stride_once.rs");

include!("cases/tests/five_stride_contact_ack_keeps_following_gap_revision_stable.rs");

include!("cases/tests/unmatched_or_stale_pose_credit_keeps_real_physics_revision.rs");

fn raw_collect(
    a: &Authority,
    peer: Entity,
    input: InputIntent,
    ordinal: u64,
) -> provenance::CollectedInput {
    provenance::CollectedInput {
        collect_ordinal: ordinal,
        peer,
        player: a.identity(peer).unwrap().player,
        epoch: input.epoch,
        input_sequence: input.sequence,
        target_tick: input.target_tick,
        collected_tick: 2,
        action: input.action,
    }
}
fn complete_provenance_move(a: &mut Authority, peer: Entity) -> Commit {
    let prepared = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    a.decide(
        &prepared,
        prepared.envelope,
        expected(prepared.record),
        2,
        1,
    )
    .unwrap()
}
include!("cases/tests/selected_move_keeps_raw_collect_origin.rs");
include!("cases/tests/successful_take_records_exact_mutation.rs");
include!("cases/tests/duplicate_offer_keeps_original_collect_origin.rs");
include!("cases/tests/refused_input_has_no_applied_origin.rs");
include!("cases/tests/replacement_motion_keeps_new_raw_actor.rs");

// One input on the channel its action uses.
fn send(
    a: &mut Authority,
    peer: Entity,
    sequence: u64,
    target_tick: u64,
    action: Action,
) -> Result<(), Refusal> {
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence,
        target_tick,
        action,
    };
    a.enqueue(peer, input, !matches!(action, Action::Move(_)))
}
fn next_tick(a: &mut Authority) -> Vec<Settled> {
    a.collect(a.tick + 1).unwrap()
}
// One Move per tick, enough of them to push older inputs out of the history.
fn settle_moves(a: &mut Authority, peer: Entity, sequences: std::ops::RangeInclusive<u64>) {
    for sequence in sequences {
        let target = a.tick + 1;
        send(a, peer, sequence, target, Action::Move(1)).unwrap();
        next_tick(a);
    }
}
include!("cases/tests/release_after_a_later_move_still_releases.rs");
include!("cases/tests/take_after_a_later_move_still_takes.rs");
include!("cases/tests/replayed_late_release_has_no_second_effect.rs");
include!("cases/tests/settled_sequence_is_not_reused_by_the_other_action_type.rs");
