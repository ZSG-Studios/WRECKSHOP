//! Local submission for a previously selected development gameplay leg.
use super::{
    InputIntent, InputOutcome, LastConfirmed, NetworkSet,
    protocol::{Control, Motion},
};
use crate::{
    client::TrialFormation,
    shared::trial::{
        AppendKind, AppendResult, Recent, TRIAL_SCHEMA, TrialApplication, TrialCarrier,
        TrialRequest,
    },
};
use bevy::prelude::*;
use lightyear::prelude::{Connected, MessageSender, client::NetcodeClient};
use std::cell::RefCell;

/// The selected application's single registered message type. Its owner
/// supplies lossless constructors and the matching complete registration.
pub(crate) trait TrialPayload: Send + Sync + Sized + 'static {
    fn register_selected(app: &mut App);
    fn setup(input: InputIntent) -> Self;
    fn motion(kind: AppendKind, value: TrialCarrier) -> Self;
}

pub(crate) fn register_trial_client<M: TrialPayload>(app: &mut App) {
    let selection = app.world().resource::<TrialApplication>();
    assert_eq!(selection.schema(), TRIAL_SCHEMA);
    super::register_with(app, M::register_selected, install::<M>);
}

fn install<M: TrialPayload>(app: &mut App) {
    app.add_systems(PostUpdate, submit::<M>.in_set(NetworkSet::Send));
}

fn submit<M: TrialPayload>(
    mut links: Query<&mut MessageSender<M>, (With<Connected>, With<NetcodeClient>)>,
    confirmed: Res<LastConfirmed>,
    mut inputs: MessageReader<TrialRequest>,
    mut outcomes: MessageReader<InputOutcome>,
    mut recent: Local<Recent>,
    mut formation: ResMut<TrialFormation>,
) {
    let (Ok(sender), Some(last)) = (links.single_mut(), confirmed.0) else {
        recent.clear();
        inputs.clear();
        outcomes.clear();
        return;
    };
    recent.reconcile(last.epoch, last.state.tick, outcomes.read());
    // Both callbacks are synchronous and borrow the same queue only for send.
    let queue = RefCell::new(sender);
    for &request in inputs.read().filter(|r| r.intent().epoch == last.epoch) {
        recent.submit(
            request,
            &mut formation.source,
            |intent| queue.borrow_mut().send::<Control>(M::setup(intent)),
            |kind, value| {
                let message = M::motion(kind, value.owned_for_append());
                queue.borrow_mut().send::<Motion>(message);
                // Normal return witnesses local buffering only.
                Some(AppendResult::Appended)
            },
        );
    }
}
