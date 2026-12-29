use super::{Screen, ViewAction, ViewState, capture::Capture, leave::Leave, session::Session};
use crate::shared::networking::{Action, InputIntent};
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
use crate::shared::trial::{
    AppendKind, AppendResult, FormationRef, ObservationError, TrialLedger, TrialRequest,
    append_setup, append_trial_original,
};
use bevy::{prelude::*, window::PrimaryWindow};
use std::{collections::VecDeque, path::Path};

const MANUAL_LEAD_TICKS: u64 = 6;

struct ScriptRow {
    after_tick: u64,
    target_tick: u64,
    action: Action,
}

pub struct Script(
    VecDeque<ScriptRow>,
    #[cfg(all(windows, debug_assertions))] Option<[u8; 32]>,
);

impl Script {
    pub fn read(path: &Path) -> Result<Self, String> {
        let source = std::fs::read_to_string(path)
            .map_err(|error| format!("could not read client input script: {error}"))?;
        Self::parse_source(&source)
    }

    fn parse_source(source: &str) -> Result<Self, String> {
        let mut rows: VecDeque<ScriptRow> = VecDeque::new();
        for (index, original) in source.lines().enumerate() {
            let line = original.split('#').next().unwrap_or_default().trim();
            if line.is_empty() {
                continue;
            }
            let fields: Vec<_> = line.split_whitespace().collect();
            let invalid = || format!("invalid client input script at line {}", index + 1);
            let [after, target, direction] = fields.as_slice() else {
                return Err(invalid());
            };
            let after_tick = after.parse::<u64>().map_err(|_| invalid())?;
            let target_tick = target.parse::<u64>().map_err(|_| invalid())?;
            let action = match *direction {
                "take" => Action::Take,
                "release" => Action::Release,
                "left" => Action::Move(-1),
                "right" => Action::Move(1),
                _ => return Err(invalid()),
            };
            if target_tick <= after_tick
                || rows.back().is_some_and(|row| after_tick < row.after_tick)
            {
                return Err(invalid());
            }
            rows.push_back(ScriptRow {
                after_tick,
                target_tick,
                action,
            });
        }
        if rows.is_empty() {
            return Err("client input script has no actions".into());
        }
        Ok(Self(
            rows,
            #[cfg(all(windows, debug_assertions))]
            None,
        ))
    }
    #[cfg(all(windows, debug_assertions))]
    pub(in crate::client) fn read_observed(path: &Path) -> Result<Self, String> {
        let source = std::fs::read_to_string(path)
            .map_err(|error| format!("could not read client input script: {error}"))?;
        Self::parse_observed_source(&source)
    }
    #[cfg(all(windows, debug_assertions))]
    fn parse_observed_source(source: &str) -> Result<Self, String> {
        use sha2::{Digest, Sha256};
        let mut parsed = Self::parse_source(source)?;
        parsed.1 = Some(Sha256::digest(source.as_bytes()).into());
        Ok(parsed)
    }
    #[cfg(all(windows, debug_assertions))]
    pub(in crate::client) fn parsed_source_digest(&self) -> Option<[u8; 32]> {
        self.1
    }
}

#[derive(Resource)]
pub(super) struct Controls {
    movement_available: bool,
    script: Option<Script>,
    begin_on_start: bool,
    manual_input: bool,
    last_manual_move: Option<(u64, u64)>,
}

impl Controls {
    pub(super) fn new(movement_available: bool, supervised: bool, script: Option<Script>) -> Self {
        let automated = supervised || script.is_some();
        Self {
            movement_available,
            begin_on_start: movement_available && automated,
            manual_input: !automated,
            script,
            last_manual_move: None,
        }
    }
}

pub(super) fn collect(
    keys: Res<ButtonInput<KeyCode>>,
    time: Res<Time<Real>>,
    windows: Query<&Window, With<PrimaryWindow>>,
    view: Res<ViewState>,
    mut controls: ResMut<Controls>,
    mut actions: MessageWriter<ViewAction>,
) {
    if controls.begin_on_start {
        controls.begin_on_start = false;
        actions.write(ViewAction::Begin);
    }
    // Keep automation isolated even after the last script row or a focus change.
    if !controls.manual_input || !windows.single().is_ok_and(|window| window.focused) {
        return;
    }
    if keys.just_pressed(KeyCode::Escape) {
        actions.write(ViewAction::Quit);
        return;
    }
    if keys.just_pressed(KeyCode::Enter) {
        actions.write(ViewAction::Begin);
    }
    let seconds = time.delta_secs().min(0.05);
    let yaw = axis(&keys, KeyCode::KeyJ, KeyCode::KeyL) as f32 * seconds * 1.5;
    let pitch = axis(&keys, KeyCode::KeyK, KeyCode::KeyI) as f32 * seconds * 1.5;
    if yaw != 0.0 || pitch != 0.0 {
        actions.write(ViewAction::Orbit { yaw, pitch });
    }
    let zoom = axis(&keys, KeyCode::KeyU, KeyCode::KeyO) as f32 * seconds * 10.0;
    if zoom != 0.0 {
        actions.write(ViewAction::Zoom(zoom));
    }
    if view.screen != Screen::Movement || !controls.movement_available {
        return;
    }
    if keys.just_pressed(KeyCode::KeyR) {
        actions.write(ViewAction::Release);
        return;
    }
    if keys.just_pressed(KeyCode::Space) {
        actions.write(ViewAction::Take);
    }
    let left = keys.any_pressed([KeyCode::KeyA, KeyCode::ArrowLeft]);
    let right = keys.any_pressed([KeyCode::KeyD, KeyCode::ArrowRight]);
    let direction = right as i8 - left as i8;
    if direction != 0 {
        actions.write(ViewAction::Move(direction));
    }
}

fn axis(keys: &ButtonInput<KeyCode>, negative: KeyCode, positive: KeyCode) -> i8 {
    keys.pressed(positive) as i8 - keys.pressed(negative) as i8
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn physical_keys_only_drive_manual_clients() {
        for (movement, supervised, scripted) in [
            (true, true, false),
            (true, false, true),
            (true, true, true),
            (true, false, false),
            (false, true, false),
            (false, false, false),
        ] {
            let mut app = App::new();
            let script = scripted.then(|| {
                Script(
                    VecDeque::new(),
                    #[cfg(all(windows, debug_assertions))]
                    None,
                )
            });
            let mut time = Time::<Real>::default();
            time.advance_by(std::time::Duration::from_millis(16));
            app.insert_resource(time)
                .insert_resource(ViewState {
                    screen: if movement {
                        Screen::Movement
                    } else {
                        Screen::Blank
                    },
                    ..default()
                })
                .insert_resource(Controls::new(movement, supervised, script))
                .init_resource::<ButtonInput<KeyCode>>()
                .add_message::<ViewAction>()
                .add_systems(Update, collect);
            app.world_mut().spawn((
                Window {
                    focused: true,
                    ..default()
                },
                PrimaryWindow,
            ));
            let mut keys = app.world_mut().resource_mut::<ButtonInput<KeyCode>>();
            for key in [
                KeyCode::Enter,
                KeyCode::KeyJ,
                KeyCode::KeyO,
                KeyCode::Space,
                KeyCode::KeyD,
            ] {
                keys.press(key);
            }
            app.update();
            let actions = app
                .world_mut()
                .resource_mut::<Messages<ViewAction>>()
                .drain()
                .collect::<Vec<_>>();
            if !movement && supervised {
                assert!(actions.is_empty());
            } else if !movement {
                assert!(matches!(
                    actions.as_slice(),
                    [
                        ViewAction::Begin,
                        ViewAction::Orbit { .. },
                        ViewAction::Zoom(_)
                    ]
                ));
            } else if supervised || scripted {
                assert!(matches!(actions.as_slice(), [ViewAction::Begin]));
            } else {
                assert!(matches!(
                    actions.as_slice(),
                    [
                        ViewAction::Begin,
                        ViewAction::Orbit { .. },
                        ViewAction::Zoom(_),
                        ViewAction::Take,
                        ViewAction::Move(1)
                    ]
                ));
            }
            app.world_mut()
                .resource_mut::<ButtonInput<KeyCode>>()
                .press(KeyCode::Escape);
            app.update();
            let actions = app
                .world_mut()
                .resource_mut::<Messages<ViewAction>>()
                .drain()
                .collect::<Vec<_>>();
            if supervised || scripted {
                assert!(actions.is_empty());
            } else {
                assert!(matches!(actions.as_slice(), [ViewAction::Quit]));
            }
        }
    }
}

pub(super) fn dispatch(
    mut actions: MessageReader<ViewAction>,
    mut controls: ResMut<Controls>,
    mut view: ResMut<ViewState>,
    mut session: ResMut<Session>,
    mut messages: MessageWriter<InputIntent>,
    mut previous_script_dispatch: Local<Option<(u64, u64)>>,
    #[cfg(target_os = "windows")] mut order: Option<ResMut<super::presenter_order::PresenterOrder>>,
    mut exit: MessageWriter<AppExit>,
    leave: Res<Leave>,
    mut capture: Option<ResMut<Capture>>,
) {
    dispatch_actions(
        &mut actions,
        &mut controls,
        &mut view,
        &mut session,
        &mut exit,
        &leave,
        capture.as_deref_mut(),
        Some(&mut *previous_script_dispatch),
        |after_tick, confirmed_tick, intent| {
            #[cfg(not(target_os = "windows"))]
            let _ = (after_tick, confirmed_tick);
            #[cfg(target_os = "windows")]
            let observed = match (after_tick, order.as_deref_mut()) {
                (Some(after_tick), Some(order)) => {
                    order.scripted_offer(after_tick, confirmed_tick, intent)
                }
                _ => None,
            };
            messages.write(intent);
            #[cfg(target_os = "windows")]
            if let Some(offer) = observed {
                offer.writer_returned = true;
            }
        },
    );
}

/// This resource is installed only by the selected developer trial. Its
/// consumer uses this same source for the lifetime of the attempt.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Resource)]
pub(crate) struct TrialFormation {
    segment_tick: u64,
    authored: bool,
    receipt: Option<std::sync::mpsc::SyncSender<TrialLedger>>,
    pub(crate) source: TrialLedger,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl TrialFormation {
    pub(crate) fn new(segment_tick: u64, authored: bool) -> Self {
        Self {
            segment_tick,
            authored,
            receipt: None,
            source: TrialLedger::new(),
        }
    }

    pub(crate) fn arm_receipt(&mut self) -> TrialReceipt {
        let (send, receive) = std::sync::mpsc::sync_channel(1);
        self.receipt = Some(send);
        TrialReceipt {
            segment_tick: self.segment_tick,
            authored: self.authored,
            receive,
        }
    }

    fn observe_script_offer(
        &mut self,
        after_tick: Option<u64>,
        confirmed_tick: u64,
        intent: InputIntent,
    ) -> Option<Result<FormationRef, ObservationError>> {
        // RP17 pairs eligibility T-4..T with targets T+12..T+16.
        let after_tick = after_tick?;
        let event = intent
            .target_tick
            .checked_sub(self.segment_tick)?
            .checked_sub(12)?;
        if event >= 5
            || intent.action != Action::Move(1)
            || intent.target_tick.checked_sub(16) != Some(after_tick)
        {
            return None;
        }
        let event = event as u8;
        let formation = self.source.form_result(event, intent, confirmed_tick);
        let formation_ref = formation.as_ref().ok().map(|root| root.get());
        let error = formation.as_ref().err();
        println!(
            "client_trial_formation event={event} epoch={} sequence={} after_tick={after_tick} confirmed_tick={confirmed_tick} target_tick={} action=right formation_ref={formation_ref:?} error={error:?}",
            intent.epoch, intent.sequence, intent.target_tick,
        );
        Some(formation)
    }
}

/// Selected in place of dispatch with its matching application queue reader.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(super) fn dispatch_trial(
    mut actions: MessageReader<ViewAction>,
    mut controls: ResMut<Controls>,
    mut view: ResMut<ViewState>,
    mut session: ResMut<Session>,
    mut messages: MessageWriter<TrialRequest>,
    mut exit: MessageWriter<AppExit>,
    leave: Res<Leave>,
    mut capture: Option<ResMut<Capture>>,
    mut trial: ResMut<TrialFormation>,
) {
    dispatch_actions(
        &mut actions,
        &mut controls,
        &mut view,
        &mut session,
        &mut exit,
        &leave,
        capture.as_deref_mut(),
        None,
        |after_tick, confirmed_tick, intent| {
            if intent.action == Action::Take {
                append_setup(&mut messages, intent);
            } else {
                let formation = trial
                    .observe_script_offer(after_tick, confirmed_tick, intent)
                    .unwrap_or(Err(ObservationError::UnexpectedFormation));
                append_trial_original(&mut messages, intent, formation);
            }
        },
    );
}

fn dispatch_actions(
    actions: &mut MessageReader<ViewAction>,
    controls: &mut Controls,
    view: &mut ViewState,
    session: &mut Session,
    exit: &mut MessageWriter<AppExit>,
    leave: &Leave,
    mut capture: Option<&mut Capture>,
    previous_script_dispatch: Option<&mut Option<(u64, u64)>>,
    mut queue: impl FnMut(Option<u64>, u64, InputIntent),
) {
    if leave.begun() {
        actions.clear();
        return;
    }
    for action in actions.read().copied() {
        match action {
            ViewAction::Begin if !session.active => {
                if controls.movement_available {
                    session.select(view);
                } else {
                    view.status = "Blank experience. No movement session configured".into();
                }
            }
            ViewAction::Orbit { yaw, pitch } => {
                view.camera_yaw = (view.camera_yaw + yaw).rem_euclid(std::f32::consts::TAU);
                view.camera_pitch = (view.camera_pitch + pitch).clamp(0.15, 1.4);
            }
            ViewAction::Zoom(delta) => {
                view.camera_distance = (view.camera_distance + delta).clamp(3.0, 30.0);
            }
            ViewAction::Take | ViewAction::Release | ViewAction::Move(_)
                if view.screen == Screen::Movement
                    && controls.manual_input
                    && controls.movement_available =>
            {
                let (Some(epoch), Some(tick)) = (session.epoch, session.confirmed_tick()) else {
                    continue;
                };
                let action = match action {
                    ViewAction::Take => Action::Take,
                    ViewAction::Release => Action::Release,
                    ViewAction::Move(direction @ (-1 | 1))
                        if controls.last_manual_move != Some((epoch, tick)) =>
                    {
                        controls.last_manual_move = Some((epoch, tick));
                        Action::Move(direction)
                    }
                    _ => continue,
                };
                if let Some(target) = tick.checked_add(MANUAL_LEAD_TICKS) {
                    if let Some(intent) =
                        prepare_intent(session, capture.as_deref_mut(), epoch, tick, target, action)
                    {
                        queue(None, tick, intent);
                    }
                }
            }
            _ => {}
        }
    }

    let (Some(script), Some(epoch), Some(tick)) = (
        controls.script.as_mut(),
        session.epoch,
        session.confirmed_tick(),
    ) else {
        return;
    };
    if view.screen != Screen::Movement {
        return;
    }
    let observe_miss = previous_script_dispatch.is_some();
    let previous_confirmed = previous_script_dispatch
        .and_then(|previous| previous.replace((epoch, tick)))
        .filter(|(previous_epoch, _)| *previous_epoch == epoch)
        .map(|(_, previous_tick)| previous_tick);
    while script.0.front().is_some_and(|row| row.after_tick <= tick) {
        let row = script.0.pop_front().expect("ready script row");
        if row.target_tick <= tick {
            eprintln!(
                "client input script missed target {} at confirmed tick {tick}",
                row.target_tick
            );
            if observe_miss {
                let pf1_frame = capture
                    .as_deref()
                    .and_then(Capture::clock_sample)
                    .map(|(frame, _)| frame);
                eprintln!(
                    "client_input_script_miss epoch={epoch} after_tick={} target_tick={} previous_confirmed={previous_confirmed:?} confirmed_tick={tick} pf1_frame={pf1_frame:?}",
                    row.after_tick, row.target_tick,
                );
            }
            exit.write(AppExit::error());
            break;
        }
        if let Some(intent) = prepare_intent(
            session,
            capture.as_deref_mut(),
            epoch,
            tick,
            row.target_tick,
            row.action,
        ) {
            queue(Some(row.after_tick), tick, intent);
        }
    }
}

fn prepare_intent(
    session: &mut Session,
    capture: Option<&mut Capture>,
    epoch: u64,
    confirmed_tick: u64,
    target_tick: u64,
    action: Action,
) -> Option<InputIntent> {
    let sequence = session.sequence.checked_add(1)?;
    session.sequence = sequence;
    if let Some(capture) = capture {
        capture.input(epoch, sequence, target_tick);
    }
    let label = match &action {
        Action::Take => "take",
        Action::Release => "release",
        Action::Move(-1) => "left",
        Action::Move(1) => "right",
        Action::Move(_) => "neutral",
    };
    println!(
        "client_input local_us={} epoch={epoch} sequence={sequence} confirmed_tick={confirmed_tick} target_tick={target_tick} action={label}",
        session.clock.elapsed().as_micros(),
    );
    Some(InputIntent {
        epoch,
        sequence,
        target_tick,
        action,
    })
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl Drop for TrialFormation {
    fn drop(&mut self) {
        if let Some(receipt) = self.receipt.take() {
            let _ = receipt.try_send(std::mem::replace(&mut self.source, TrialLedger::new()));
        }
    }
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(crate) struct TrialReceipt {
    segment_tick: u64,
    authored: bool,
    receive: std::sync::mpsc::Receiver<TrialLedger>,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl TrialReceipt {
    pub(crate) fn write(
        self,
        mut out: impl std::io::Write,
        app_exit_ok: bool,
        pf1_closed: Option<bool>,
    ) -> std::io::Result<()> {
        let mode = if self.authored { "authored" } else { "passive" };
        let segment = self.segment_tick;
        let Ok(source) = self.receive.try_recv() else {
            return writeln!(
                out,
                "client_trial_source_end segment_tick={segment} mode={mode} ledger=unavailable app_exit_ok={app_exit_ok} pf1_closed={pf1_closed:?}"
            );
        };
        let ledger = source.ledger();
        let mut pending = 0;
        let mut not_appended = 0;
        let mut rows = 0;
        let mut unmatched_rows = 0;
        for attempt in ledger.attempts() {
            let Some(formation) = ledger.formations().find(|f| f.root == attempt.root) else {
                unmatched_rows += 1;
                continue;
            };
            let kind = match attempt.kind {
                AppendKind::Original => "original",
                AppendKind::Retry => "retry",
            };
            let (completion_ordinal, result) = match attempt.completion {
                Some((ordinal, AppendResult::Appended)) => (Some(ordinal), "appended"),
                Some((ordinal, AppendResult::NotAppended)) => {
                    not_appended += 1;
                    (Some(ordinal), "not_appended")
                }
                None => {
                    pending += 1;
                    (None, "unknown")
                }
            };
            let intent = formation.intent;
            writeln!(
                out,
                "client_trial_occurrence event={} epoch={} sequence={} target_tick={} formation_ref={} occurrence_ref={} kind={kind} completion_ordinal={completion_ordinal:?} result={result}",
                formation.event,
                intent.epoch,
                intent.sequence,
                intent.target_tick,
                formation.root.get(),
                attempt.occurrence.get(),
            )?;
            rows += 1;
        }
        let formations = ledger.formations().count();
        let missing_formations = if self.authored {
            5_usize.saturating_sub(formations)
        } else {
            0
        };
        let unsubmitted_originals = ledger
            .formations()
            .filter(|f| {
                !ledger
                    .attempts()
                    .any(|a| a.root == f.root && a.kind == AppendKind::Original)
            })
            .count();
        let losses = source.losses();
        let locally_accounted = if self.authored {
            source.locally_accounted()
        } else {
            formations == 0
                && rows == 0
                && unmatched_rows == 0
                && ledger.first_error().is_none()
                && losses.formation_failures == 0
                && losses.unavailable_pairs == 0
                && losses.unmatched_completions == 0
        };
        writeln!(
            out,
            "client_trial_source_end segment_tick={segment} mode={mode} ledger=observed app_exit_ok={app_exit_ok} pf1_closed={pf1_closed:?} formations={formations} occurrences={rows} pending={pending} not_appended={not_appended} missing_formations={missing_formations} unsubmitted_originals={unsubmitted_originals} unmatched_rows={unmatched_rows} formation_failures={} unavailable_pairs={} unmatched_completions={} locally_accounted={locally_accounted}",
            losses.formation_failures, losses.unavailable_pairs, losses.unmatched_completions,
        )
    }
}

#[cfg(all(test, debug_assertions, feature = "gameplay-trial"))]
mod receipt_tests {
    use super::*;
    use crate::shared::trial::Recent;

    #[test]
    fn receipt_preserves_original_retry_and_unknown_results() {
        let mut trial = TrialFormation::new(100, true);
        let receipt = trial.arm_receipt();
        let mut recent = Recent::default();
        for event in 0..2 {
            let intent = InputIntent {
                epoch: 7,
                sequence: u64::from(event) + 2,
                target_tick: 112 + u64::from(event),
                action: Action::Move(1),
            };
            let formation = trial.source.form_result(event, intent, 100);
            recent.submit(
                TrialRequest::Authored(crate::shared::trial::FormedTrialIntent::from_result(
                    intent, formation,
                )),
                &mut trial.source,
                |_| panic!("motion must not use the setup callback"),
                |kind, value| match (kind, value.intent().sequence) {
                    (AppendKind::Original, 2) => Some(AppendResult::Appended),
                    (AppendKind::Retry, 2) => None,
                    (AppendKind::Original, 3) => Some(AppendResult::NotAppended),
                    _ => panic!("unexpected invocation"),
                },
            );
        }
        drop(trial);
        let mut output = Vec::new();
        receipt.write(&mut output, true, Some(true)).unwrap();
        let text = String::from_utf8(output).unwrap();
        let lines: Vec<_> = text.lines().collect();
        assert_eq!(lines.len(), 4);
        assert_eq!(
            lines[0],
            "client_trial_occurrence event=0 epoch=7 sequence=2 target_tick=112 formation_ref=1 occurrence_ref=1 kind=original completion_ordinal=Some(1) result=appended"
        );
        assert!(lines[1].ends_with(
            "formation_ref=1 occurrence_ref=2 kind=retry completion_ordinal=None result=unknown"
        ));
        assert!(lines[2].ends_with("formation_ref=2 occurrence_ref=3 kind=original completion_ordinal=Some(2) result=not_appended"));
        assert!(
            lines[3]
                .contains("pending=1 not_appended=1 missing_formations=3 unsubmitted_originals=0")
        );
        assert!(lines[3].ends_with("locally_accounted=false"));
    }

    #[test]
    fn receipt_distinguishes_passive_from_missing_ledger() {
        let mut trial = TrialFormation::new(100, false);
        let receipt = trial.arm_receipt();
        drop(trial);
        let mut output = Vec::new();
        receipt.write(&mut output, true, Some(true)).unwrap();
        let text = String::from_utf8(output).unwrap();
        assert_eq!(text.lines().count(), 1);
        assert!(text.contains("mode=passive ledger=observed app_exit_ok=true pf1_closed=Some(true) formations=0 occurrences=0"));
        assert!(text.trim_end().ends_with("locally_accounted=true"));

        let mut trial = TrialFormation::new(100, true);
        let receipt = trial.arm_receipt();
        let mut output = Vec::new();
        receipt.write(&mut output, false, None).unwrap();
        assert_eq!(String::from_utf8(output).unwrap(), "client_trial_source_end segment_tick=100 mode=authored ledger=unavailable app_exit_ok=false pf1_closed=None
");
    }
}

#[cfg(all(test, windows, debug_assertions))]
mod load_witness_tests {
    use super::*;
    #[test]
    fn selected_success_digest_is_consumed_source() {
        use sha2::{Digest, Sha256};
        let source = "1 2 take\n2 3 right\n";
        let parsed = Script::parse_observed_source(source).unwrap();
        let expected: [u8; 32] = Sha256::digest(source.as_bytes()).into();
        assert_eq!(parsed.parsed_source_digest(), Some(expected));
    }
    #[test]
    fn failed_or_unobserved_source_has_no_load_witness() {
        assert!(Script::parse_observed_source("not a script").is_err());
        assert!(Script::parse_observed_source("").is_err());
        assert_eq!(
            Script::parse_source("1 2 take\n")
                .unwrap()
                .parsed_source_digest(),
            None
        );
    }
    #[test]
    fn equal_actions_do_not_alias_distinct_consumed_bytes() {
        let a = Script::parse_observed_source("1 2 take\n").unwrap();
        let b = Script::parse_observed_source("1 2 take # retained comment\n").unwrap();
        assert_eq!(a.0.len(), b.0.len());
        assert_eq!(a.0[0].target_tick, b.0[0].target_tick);
        assert_ne!(a.parsed_source_digest(), b.parsed_source_digest());
    }
}
