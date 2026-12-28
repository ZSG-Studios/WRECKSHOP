use super::{Screen, ViewAction, ViewState, capture::Capture, leave::Leave, session::Session};
use crate::shared::networking::{Action, InputIntent};
use bevy::{prelude::*, window::PrimaryWindow};
use std::{collections::VecDeque, path::Path};

const MANUAL_LEAD_TICKS: u64 = 6;

struct ScriptRow {
    after_tick: u64,
    target_tick: u64,
    action: Action,
}

pub struct Script(VecDeque<ScriptRow>);

impl Script {
    pub fn read(path: &Path) -> Result<Self, String> {
        let source = std::fs::read_to_string(path)
            .map_err(|error| format!("could not read client input script: {error}"))?;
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
        Ok(Self(rows))
    }
}

#[derive(Resource)]
pub(super) struct Controls {
    movement_available: bool,
    script: Option<Script>,
    begin_on_start: bool,
    manual_movement: bool,
    last_manual_move: Option<(u64, u64)>,
}

impl Controls {
    pub(super) fn new(movement_available: bool, supervised: bool, script: Option<Script>) -> Self {
        Self {
            movement_available,
            begin_on_start: movement_available && (supervised || script.is_some()),
            manual_movement: movement_available && !supervised && script.is_none(),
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
    if !windows.single().is_ok_and(|window| window.focused) {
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
    if view.screen != Screen::Movement || !controls.manual_movement {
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

pub(super) fn dispatch(
    mut actions: MessageReader<ViewAction>,
    mut controls: ResMut<Controls>,
    mut view: ResMut<ViewState>,
    mut session: ResMut<Session>,
    mut messages: MessageWriter<InputIntent>,
    mut exit: MessageWriter<AppExit>,
    leave: Res<Leave>,
    mut capture: Option<ResMut<Capture>>,
) {
    if leave.begun() {
        actions.clear();
        return;
    }
    for action in actions.read().copied() {
        match action {
            ViewAction::Begin if !session.active => {
                if controls.movement_available {
                    session.select(&mut view);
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
                if view.screen == Screen::Movement && controls.manual_movement =>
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
                    send(
                        &mut session,
                        &mut messages,
                        capture.as_deref_mut(),
                        epoch,
                        tick,
                        target,
                        action,
                    );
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
    while script.0.front().is_some_and(|row| row.after_tick <= tick) {
        let row = script.0.pop_front().expect("ready script row");
        if row.target_tick <= tick {
            eprintln!(
                "client input script missed target {} at confirmed tick {tick}",
                row.target_tick
            );
            exit.write(AppExit::error());
            break;
        }
        send(
            &mut session,
            &mut messages,
            capture.as_deref_mut(),
            epoch,
            tick,
            row.target_tick,
            row.action,
        );
    }
}

fn send(
    session: &mut Session,
    messages: &mut MessageWriter<InputIntent>,
    capture: Option<&mut Capture>,
    epoch: u64,
    confirmed_tick: u64,
    target_tick: u64,
    action: Action,
) {
    let Some(sequence) = session.sequence.checked_add(1) else {
        return;
    };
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
    messages.write(InputIntent {
        epoch,
        sequence,
        target_tick,
        action,
    });
}
