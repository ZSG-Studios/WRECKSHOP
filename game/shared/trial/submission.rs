//! Selected developer trial client input stream.
//! Replace the existing local stream for that profile, never run both readers.
#![cfg(all(debug_assertions, feature = "client"))]

use super::{
    Action, InputIntent, InputOutcome,
    carrier::{FormedTrialIntent, TrialCarrier, TrialSource},
    occurrence::{AppendKind, AppendResult, ObservationError},
    trial_input::FormationRef,
};
use bevy::prelude::{Message, MessageWriter};
use std::collections::VecDeque;

#[derive(Clone, Copy, Message)]
pub(crate) enum TrialRequest {
    Setup(InputIntent),
    Authored(FormedTrialIntent),
}

impl TrialRequest {
    pub(crate) fn intent(&self) -> &InputIntent {
        match self {
            Self::Setup(intent) => intent,
            Self::Authored(formed) => formed.intent(),
        }
    }
}

pub(crate) fn append_trial_original(
    messages: &mut MessageWriter<'_, TrialRequest>,
    intent: InputIntent,
    formation: Result<FormationRef, ObservationError>,
) {
    messages.write(TrialRequest::Authored(FormedTrialIntent::from_result(
        intent, formation,
    )));
}

// The setup Take shares local ordering but never owns a formation.
pub(crate) fn append_setup(messages: &mut MessageWriter<'_, TrialRequest>, intent: InputIntent) {
    messages.write(TrialRequest::Setup(intent));
}

// Use as the selected caller's recent entries. Keep its existing no-link
// clear of unread inputs and outcomes and clear this queue at the same time.
#[derive(Default)]
pub(crate) struct Recent(VecDeque<TrialRequest>);

impl Recent {
    pub(crate) fn clear(&mut self) {
        self.0.clear();
    }

    // Once before consuming requests, including updates without new requests.
    pub(crate) fn reconcile<'a>(
        &mut self,
        epoch: u64,
        confirmed_tick: u64,
        outcomes: impl Iterator<Item = &'a InputOutcome>,
    ) {
        self.0
            .retain(|r| r.intent().epoch == epoch && r.intent().target_tick > confirmed_tick);
        for reply in outcomes.filter(|o| o.epoch == epoch) {
            self.0.retain(|r| {
                r.intent().sequence > reply.settled_through && r.intent().sequence != reply.sequence
            });
        }
    }

    // One call per existing same-epoch request, in reader order. Each callback
    // performs its one real local append synchronously. No observer sends.
    pub(crate) fn submit<const N: usize>(
        &mut self,
        request: TrialRequest,
        source: &mut TrialSource<N>,
        control: impl FnOnce(InputIntent),
        mut motion: impl FnMut(AppendKind, &TrialCarrier) -> Option<AppendResult>,
    ) {
        match request.intent().action {
            Action::Take | Action::Release => {
                control(*request.intent());
                crate::client::play::trace_transport_queue(*request.intent(), false);
            }
            Action::Move(_) => {
                if self.0.len() == 8 {
                    self.0.pop_front();
                }
                let mut append = |entry: TrialRequest, kind| {
                    let value = match entry {
                        TrialRequest::Authored(formed) => source.begin_formed(&formed, kind),
                        TrialRequest::Setup(input) => source.begin(input, None, kind),
                    };
                    let completion = motion(kind, &value);
                    if let Some(result) = completion {
                        source.finish(&value, kind, result);
                    }
                    crate::client::play::trace_transport_queue(
                        *entry.intent(),
                        kind == AppendKind::Retry,
                    );
                };
                for &entry in &self.0 {
                    append(entry, AppendKind::Retry);
                }
                append(request, AppendKind::Original);
                self.0.push_back(request);
            }
        }
    }
}
