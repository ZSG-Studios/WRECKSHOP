//! Bounded presentation witnesses for the separate supervised Windows D29 case.
use crate::shared::networking::{ConfirmedState, InputIntent};
use bevy::prelude::{App, Resource};
use std::sync::mpsc::{Receiver, SyncSender, sync_channel};

#[derive(Clone, Copy)]
pub(crate) enum OriginalClient {
    A,
    B,
}

/// Claimed binding provided by the case owner. Verify these values against the
/// retained original artifacts, including the Windows instance and run scope.
#[derive(Clone, Copy)]
pub(crate) struct Binding {
    pub run: u64,
    pub session: u64,
    pub windows_instance: u64,
    pub host_process: u32,
    pub client_process: u32,
    pub role: OriginalClient,
    pub attempt: u32,
    pub script_sha256: Option<[u8; 32]>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Bounds {
    pub raw: i64,
    pub lower: i64,
    pub upper: i64,
}

impl Bounds {
    fn from_raw(raw: i64) -> Option<Self> {
        if raw <= 0 {
            return None;
        }
        Some(Self {
            raw,
            lower: raw.checked_sub(1)?,
            upper: raw.checked_add(1)?,
        })
    }
}

#[derive(Clone, Copy)]
pub(crate) struct BaselineApplied {
    pub epoch: u64,
    pub state: ConfirmedState,
    pub view_installed: bool,
    pub counter: Option<Bounds>,
}

#[derive(Clone, Copy)]
pub(crate) struct FirstScriptOffer {
    pub after_tick: u64,
    pub confirmed_tick: u64,
    pub intent: InputIntent,
    pub counter: Option<Bounds>,
    pub writer_returned: bool,
}

#[derive(Clone, Copy)]
pub(crate) struct PresenterReceipt {
    pub binding: Binding,
    pub frequency: Option<i64>,
    pub baseline: Option<BaselineApplied>,
    pub first_offer: Option<FirstScriptOffer>,
    pub additional_baselines: u64,
}

#[derive(Resource)]
pub(super) struct PresenterOrder {
    receipt: PresenterReceipt,
    retained: SyncSender<PresenterReceipt>,
}

/// Call only in the separately selected ordinary D29 client app builder, after
/// supervised selection and before the first app update. Retain the receiver
/// with the original client's artifacts. Empty or disconnected stays unavailable.
pub(crate) fn arm(
    app: &mut App,
    supervised: bool,
    binding: Binding,
) -> Option<Receiver<PresenterReceipt>> {
    if !supervised || app.world().contains_resource::<PresenterOrder>() {
        return None;
    }
    let (retained, receiver) = sync_channel(1);
    app.insert_resource(PresenterOrder {
        receipt: PresenterReceipt {
            binding,
            frequency: frequency(),
            baseline: None,
            first_offer: None,
            additional_baselines: 0,
        },
        retained,
    });
    #[cfg(debug_assertions)]
    super::peer_observation::arm(app);
    Some(receiver)
}

impl PresenterOrder {
    pub(super) fn baseline_applied(
        &mut self,
        epoch: u64,
        state: ConfirmedState,
        view_installed: bool,
    ) {
        if self.receipt.baseline.is_some() {
            self.receipt.additional_baselines = self.receipt.additional_baselines.saturating_add(1);
        } else {
            self.receipt.baseline = Some(BaselineApplied {
                epoch,
                state,
                view_installed,
                counter: self.receipt.frequency.and_then(|_| counter()),
            });
        }
    }

    pub(super) fn scripted_offer(
        &mut self,
        after_tick: u64,
        confirmed_tick: u64,
        intent: InputIntent,
    ) -> Option<&mut FirstScriptOffer> {
        if self.receipt.first_offer.is_some() {
            return None;
        }
        Some(self.receipt.first_offer.insert(FirstScriptOffer {
            after_tick,
            confirmed_tick,
            intent,
            counter: self.receipt.frequency.and_then(|_| counter()),
            writer_returned: false,
        }))
    }
}

impl Drop for PresenterOrder {
    fn drop(&mut self) {
        // One process-local snapshot. Its absence is evidence unavailability.
        let _ = self.retained.try_send(self.receipt);
    }
}

#[link(name = "kernel32")]
unsafe extern "system" {
    fn QueryPerformanceFrequency(output: *mut i64) -> i32;
    fn QueryPerformanceCounter(output: *mut i64) -> i32;
}

fn frequency() -> Option<i64> {
    let mut value = 0_i64;
    // SAFETY: Windows receives a valid writable LARGE_INTEGER for this call.
    let ok = unsafe { QueryPerformanceFrequency(&mut value) };
    (ok != 0 && value > 0).then_some(value)
}

fn counter() -> Option<Bounds> {
    let mut value = 0_i64;
    // SAFETY: Windows receives a valid writable LARGE_INTEGER for this call.
    let ok = unsafe { QueryPerformanceCounter(&mut value) };
    if ok == 0 {
        return None;
    }
    Bounds::from_raw(value)
}

#[cfg(debug_assertions)]
impl PresenterReceipt {
    /// Format one complete local observation. Retained stream and run checks
    /// belong to the independently bound consumer.
    pub(in crate::client) fn contact_denial_line(self) -> Option<String> {
        use crate::shared::networking::Action;

        let binding = self.binding;
        let frequency = self.frequency.filter(|frequency| *frequency > 0)?;
        let baseline = self.baseline?;
        let counter = baseline.counter?.contact_denial_json()?;
        if binding.attempt != 1 || !baseline.view_installed || self.additional_baselines != 0 {
            return None;
        }

        let (role, digest, offer_json) = match (
            binding.role,
            binding.script_sha256,
            self.first_offer,
        ) {
            (OriginalClient::A, Some(digest), Some(offer))
                if offer.writer_returned && offer.intent.action == Action::Take =>
            {
                let offer_counter = offer.counter?.contact_denial_json()?;
                let entry = format!(
                    concat!(
                        "{{\"after_tick\":{},\"confirmed_tick\":{},",
                        "\"intent\":{{\"epoch\":{},\"sequence\":{},\"target_tick\":{},\"action\":\"Take\"}},",
                        "\"counter\":{},\"writer_returned\":true}}"
                    ),
                    offer.after_tick,
                    offer.confirmed_tick,
                    offer.intent.epoch,
                    offer.intent.sequence,
                    offer.intent.target_tick,
                    offer_counter
                );
                ("A", format!("{digest:?}"), entry)
            }
            (OriginalClient::B, None, None) => ("B", "null".into(), "null".into()),
            _ => return None,
        };

        let state = baseline.state;
        let owner = state
            .owner
            .map_or_else(|| "null".into(), |owner| owner.to_string());
        // Only typed numbers, fixed-size numeric arrays and closed tokens reach this line.
        Some(format!(
            concat!(
                "client_d29_presenter_v1 {{\"result\":{{\"Ok\":null}},\"receipt\":{{",
                "\"binding\":{{\"run\":{},\"session\":{},\"windows_instance\":{},",
                "\"host_process\":{},\"client_process\":{},\"role\":\"{}\",\"attempt\":{},\"script_sha256\":{}}},",
                "\"frequency\":{},\"baseline\":{{\"epoch\":{},",
                "\"state\":{{\"tick\":{},\"body_id\":{},\"position_mm\":{:?},\"owner\":{},\"revision\":{},\"contacts\":{}}},",
                "\"view_installed\":true,\"counter\":{}}},\"first_offer\":{},\"additional_baselines\":{}}}}}\n"
            ),
            binding.run,
            binding.session,
            binding.windows_instance,
            binding.host_process,
            binding.client_process,
            role,
            binding.attempt,
            digest,
            frequency,
            baseline.epoch,
            state.tick,
            state.body_id,
            state.position_mm,
            owner,
            state.revision,
            state.contacts,
            counter,
            offer_json,
            self.additional_baselines
        ))
    }
}

#[cfg(debug_assertions)]
impl Bounds {
    fn contact_denial_json(self) -> Option<String> {
        if Self::from_raw(self.raw) != Some(self) {
            return None;
        }
        let Self { raw, lower, upper } = self;
        Some(format!(
            "{{\"raw\":{raw},\"lower\":{lower},\"upper\":{upper}}}"
        ))
    }
}

#[cfg(all(test, debug_assertions))]
mod tests {
    use super::*;
    use crate::shared::networking::Action;

    fn original_a() -> PresenterReceipt {
        PresenterReceipt {
            binding: Binding {
                run: 81,
                session: 82,
                windows_instance: 99,
                host_process: 9,
                client_process: 11,
                role: OriginalClient::A,
                attempt: 1,
                script_sha256: Some([7; 32]),
            },
            frequency: Some(10_000_000),
            baseline: Some(BaselineApplied {
                epoch: 1,
                state: ConfirmedState {
                    tick: 695,
                    body_id: 17,
                    position_mm: [-100, 0, 0],
                    owner: None,
                    revision: 2,
                    contacts: 0,
                },
                view_installed: true,
                counter: Bounds::from_raw(100),
            }),
            first_offer: Some(FirstScriptOffer {
                after_tick: 1024,
                confirmed_tick: 1024,
                intent: InputIntent {
                    epoch: 1,
                    sequence: 1,
                    target_tick: 1030,
                    action: Action::Take,
                },
                counter: Bounds::from_raw(103),
                writer_returned: true,
            }),
            additional_baselines: 0,
        }
    }

    fn original_b() -> PresenterReceipt {
        let mut receipt = original_a();
        receipt.binding.client_process = 12;
        receipt.binding.role = OriginalClient::B;
        receipt.binding.script_sha256 = None;
        let baseline = receipt.baseline.as_mut().unwrap();
        baseline.epoch = 2;
        baseline.state.tick = 1024;
        baseline.state.owner = Some(301);
        baseline.state.revision = 3;
        baseline.counter = Bounds::from_raw(101);
        receipt.first_offer = None;
        receipt
    }

    include!("cases/presenter_order/an_incomplete_presentation_formats_no_line.rs");
    include!("cases/presenter_order/the_presenter_lines_match_the_checked_in_originals.rs");
}
