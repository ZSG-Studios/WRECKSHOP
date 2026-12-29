//! Independent local cases only. No inferred delivery or fixture activation.
use super::*;

fn right(event: u8) -> InputIntent {
    InputIntent {
        epoch: 1,
        sequence: 2 + u64::from(event),
        target_tick: 1012 + u64::from(event),
        action: Action::Move(1),
    }
}

#[test]
fn owned_copy_keeps_pair_and_retry_gets_a_new_occurrence() {
    let mut source = TrialSource::<6>::new();
    let input = right(0);
    let entry = FormedTrialIntent::from_result(input, source.form_result(0, input, 996));
    let initial = source.begin_formed(&entry, AppendKind::Original);
    let owned = initial.owned_for_append();
    assert_eq!(owned.intent(), &input);
    let first = initial.pair().unwrap();
    assert_eq!(owned.pair(), Some(first));
    source.finish(&initial, AppendKind::Original, AppendResult::Appended);
    let retry = source.begin_formed(&entry, AppendKind::Retry);
    let second = retry.pair().unwrap();
    assert_eq!(second.formation, first.formation);
    assert_ne!(second.occurrence, first.occurrence);
    assert_eq!(retry.intent(), &input);
    source.finish(&retry, AppendKind::Retry, AppendResult::Appended);

    for event in 1..5 {
        let input = right(event);
        let root = source
            .form_result(event, input, 996 + u64::from(event))
            .unwrap();
        let value = source.begin(input, Some(root), AppendKind::Original);
        source.finish(&value, AppendKind::Original, AppendResult::Appended);
    }
    assert_eq!(source.ledger().formations().count(), 5);
    assert_eq!(source.ledger().attempts().count(), 6);
    assert!(source.locally_accounted());
}

#[test]
fn failed_formation_preserves_the_unpaired_action() {
    let mut source = TrialSource::<1>::new();
    let input = right(1);
    let result = source.form_result(1, input, 997);
    assert_eq!(result, Err(ObservationError::UnexpectedFormation));
    let entry = FormedTrialIntent::from_result(input, result);
    let value = source.begin_formed(&entry, AppendKind::Original);
    assert_eq!(value.owned_for_append().intent(), &input);
    assert_eq!(value.owned_for_append().pair(), None);
    source.finish(&value, AppendKind::Original, AppendResult::Appended);
    assert_eq!(source.losses().formation_failures, 1);
    assert_eq!(source.losses().unavailable_pairs, 1);
    assert_eq!(source.ledger().attempts().count(), 0);
    assert!(!source.locally_accounted());
}

#[test]
fn full_ledger_preserves_retry_without_reusing_the_first_pair() {
    let mut source = TrialSource::<1>::new();
    let input = right(0);
    let root = source.form_result(0, input, 996).unwrap();
    let first = source.begin(input, Some(root), AppendKind::Original);
    source.finish(&first, AppendKind::Original, AppendResult::Appended);
    let retry = source.begin(input, Some(root), AppendKind::Retry);
    assert_eq!(retry.intent(), &input);
    assert_eq!(retry.pair(), None);
    assert_eq!(
        source.ledger().first_error(),
        Some(ObservationError::Capacity)
    );
    assert_eq!(source.ledger().attempts().count(), 1);
    assert_eq!(source.losses().unavailable_pairs, 1);
}

#[test]
fn missing_and_unsuccessful_callbacks_are_distinct() {
    let mut source = TrialSource::<2>::new();
    let input = right(0);
    let root = source.form_result(0, input, 996).unwrap();
    let first = source.begin(input, Some(root), AppendKind::Original);
    let second = source.begin(input, Some(root), AppendKind::Retry);
    source.finish(&second, AppendKind::Retry, AppendResult::NotAppended);
    source.finish(&second, AppendKind::Retry, AppendResult::Appended);
    let mut rows = source.ledger().attempts();
    let missing = rows.next().unwrap();
    assert_eq!(missing.occurrence, first.pair().unwrap().occurrence);
    assert_eq!(missing.completion, None);
    assert_eq!(
        rows.next().unwrap().completion,
        Some((1, AppendResult::NotAppended))
    );
    assert_eq!(source.losses().unmatched_completions, 1);
    assert!(!source.locally_accounted());
}

#[cfg(feature = "client")]
#[test]
fn borrowed_callback_cannot_close_an_unobserved_append() {
    let mut recent = Recent::default();
    let mut source = TrialSource::<3>::new();
    let mut calls = Vec::new();
    for event in 0..2 {
        let input = right(event);
        let root = source.form_result(event, input, 996 + u64::from(event));
        let request = TrialRequest::Authored(FormedTrialIntent::from_result(input, root));
        recent.submit(
            request,
            &mut source,
            |_| panic!("unexpected setup action"),
            |kind, value| {
                assert_eq!(value.provenance().unwrap().kind, kind);
                let owned = value.owned_for_append();
                calls.push((
                    *owned.intent(),
                    owned.pair().unwrap(),
                    owned.provenance().unwrap(),
                ));
                if calls.len() == 2 {
                    None
                } else {
                    Some(AppendResult::Appended)
                }
            },
        );
    }
    assert_eq!(calls.len(), 3);
    let labels = calls
        .iter()
        .map(|c| (c.2.event, c.2.kind))
        .collect::<Vec<_>>();
    assert_eq!(
        labels,
        [
            (0, AppendKind::Original),
            (0, AppendKind::Retry),
            (1, AppendKind::Original)
        ]
    );
    assert_eq!(
        [calls[0].0, calls[1].0, calls[2].0],
        [right(0), right(0), right(1)]
    );
    assert_eq!(calls[0].1.formation, calls[1].1.formation);
    assert_ne!(calls[0].1.occurrence, calls[1].1.occurrence);
    assert_ne!(calls[1].1.formation, calls[2].1.formation);
    let mut rows = source.ledger().attempts();
    assert_eq!(
        rows.next().unwrap().completion,
        Some((1, AppendResult::Appended))
    );
    let retry = rows.next().unwrap();
    assert_eq!(retry.kind, AppendKind::Retry);
    assert_eq!(retry.completion, None);
    assert_eq!(
        rows.next().unwrap().completion,
        Some((2, AppendResult::Appended))
    );
    assert!(rows.next().is_none());
}

#[test]
fn source_labels_survive_reversed_observation_and_owned_copies() {
    let mut source = TrialSource::<10>::new();
    for event in 0..5 {
        let intent = right(event);
        let root = source
            .form_result(event, intent, 996 + u64::from(event))
            .unwrap();
        let original = source.begin(intent, Some(root), AppendKind::Original);
        source.finish(&original, AppendKind::Original, AppendResult::Appended);
        let retry = source.begin(intent, Some(root), AppendKind::Retry);
        let first_seen = retry.owned_for_append();
        let last_seen = original.owned_for_append();
        for (value, expected) in [
            (&first_seen, AppendKind::Retry),
            (&last_seen, AppendKind::Original),
        ] {
            let facts = value.provenance().unwrap();
            assert_eq!(facts.event, event);
            assert_eq!(facts.kind, expected);
            assert_eq!(facts.pair.formation, root);
            assert_eq!(Some(facts.pair), value.pair());
            assert_eq!(value.intent(), &intent);
            assert_eq!(value.owned_for_append().provenance(), Some(facts));
        }
        assert_ne!(first_seen.pair(), last_seen.pair());
        source.finish(&retry, AppendKind::Retry, AppendResult::Appended);
    }
    assert!(source.locally_accounted());
}

#[test]
fn mismatched_formation_never_labels_another_action() {
    let mut source = TrialSource::<2>::new();
    let root = source.form_result(0, right(0), 996).unwrap();
    let value = source.begin(right(1), Some(root), AppendKind::Original);
    assert_eq!(value.owned_for_append().provenance(), None);
    assert_eq!(value.intent(), &right(1));
    assert_eq!(source.losses().unavailable_pairs, 1);
    assert_eq!(source.ledger().attempts().count(), 0);
}

#[test]
fn retry_without_an_original_invocation_is_never_promoted() {
    let mut source = TrialSource::<1>::new();
    let root = source.form_result(0, right(0), 996).unwrap();
    let value = source.begin(right(0), Some(root), AppendKind::Retry);
    assert_eq!(value.provenance(), None);
    assert_eq!(value.intent(), &right(0));
    assert_eq!(
        source.ledger().first_error(),
        Some(ObservationError::UnexpectedKind)
    );
    assert_eq!(source.losses().unavailable_pairs, 1);
}

#[cfg(feature = "client")]
#[test]
fn five_unsettled_offers_fit_and_excess_preserves_the_action() {
    let mut source = TrialLedger::new();
    let mut recent = Recent::default();
    let mut calls = [0; 5];
    for event in 0..5 {
        let input = right(event);
        let root = source.form_result(event, input, 996 + u64::from(event));
        let request = TrialRequest::Authored(FormedTrialIntent::from_result(input, root));
        recent.submit(
            request,
            &mut source,
            |_| panic!("unexpected setup"),
            |kind, value| {
                assert_eq!(value.provenance().unwrap().kind, kind);
                let label = value.provenance().unwrap();
                let count = &mut calls[usize::from(label.event)];
                assert_eq!(value.intent(), &right(label.event));
                assert_eq!(
                    label.kind,
                    if *count == 0 {
                        AppendKind::Original
                    } else {
                        AppendKind::Retry
                    }
                );
                *count += 1;
                Some(AppendResult::Appended)
            },
        );
    }
    assert_eq!(calls, [5, 4, 3, 2, 1]);
    assert!(source.locally_accounted());
    let first = source.ledger().formations().next().unwrap().root;
    let excess = source.begin(right(0), Some(first), AppendKind::Retry);
    assert_eq!(excess.intent(), &right(0));
    assert!(excess.provenance().is_none());
    assert_eq!(source.ledger().attempts().count(), 15);
    assert_eq!(
        source.ledger().first_error(),
        Some(ObservationError::Capacity)
    );
    assert_eq!(source.losses().unavailable_pairs, 1);
    assert!(!source.locally_accounted());
}
