use bevy::prelude::*;
use bevy_rapier2d::prelude as physics2d;
use bevy_rapier3d::prelude as physics3d;

use crate::shared::networking::TICK_DURATION;

pub const LIMIT_MM: i32 = 9_000;
pub const STEP_MM: i32 = 10;
pub const SENSOR_X_MM: i32 = 0;
pub const SENSOR_HALF_EXTENTS_M: Vec3 = Vec3::new(0.050, 0.100, 0.100);
pub const BODY_HALF_EXTENT_M: f32 = 0.025;

#[derive(SystemSet, Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum LaneSet {
    /// Apply the accepted motion before Rapier syncs the new transform.
    Apply,
    /// Drain the contact cursor after Rapier finishes the same fixed step.
    Finish,
}

#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct Contact {
    pub began: bool,
    pub ended: bool,
    pub overlapping: bool,
}

#[derive(Resource)]
pub struct Lane {
    body: Entity,
    sensor: Entity,
    x_mm: i32,
    pending: Option<i32>,
    contact: Contact,
    seed_overlap: bool,
}

impl Lane {
    pub fn x_mm(&self) -> i32 {
        self.x_mm
    }

    pub fn contact(&self) -> Contact {
        self.contact
    }

    /// Stage one direction already accepted by the authority.
    pub fn queue_step(&mut self, direction: i32) -> bool {
        if !(-1..=1).contains(&direction) || self.pending.is_some() || self.seed_overlap {
            return false;
        }
        self.pending = Some(direction);
        true
    }

    /// Establish the restored contact state before accepting another movement.
    pub fn seed_overlap_on_next_tick(&mut self) {
        self.pending = None;
        self.seed_overlap = true;
    }
}

pub fn register(app: &mut App) {
    install(app);
    super::register_message_cleanup(app);
}

fn install(app: &mut App) {
    // The enclosing authority owns Bevy's fixed clock.
    let dt = TICK_DURATION.as_secs_f32();
    app.insert_resource(physics2d::TimestepMode::Fixed { dt, substeps: 1 })
        .insert_resource(physics3d::TimestepMode::Fixed { dt, substeps: 1 })
        .add_plugins((
            physics2d::RapierPhysicsPlugin::<physics2d::NoUserData>::default().in_fixed_schedule(),
            physics3d::RapierPhysicsPlugin::<physics3d::NoUserData>::default().in_fixed_schedule(),
        ))
        .configure_sets(
            FixedUpdate,
            (
                LaneSet::Apply,
                physics2d::PhysicsSet::SyncBackend,
                physics2d::PhysicsSet::StepSimulation,
                physics2d::PhysicsSet::Writeback,
                physics3d::PhysicsSet::SyncBackend,
                physics3d::PhysicsSet::StepSimulation,
                physics3d::PhysicsSet::Writeback,
                LaneSet::Finish,
            )
                .chain(),
        )
        .add_systems(
            FixedUpdate,
            (apply.in_set(LaneSet::Apply), finish.in_set(LaneSet::Finish)),
        );
}

/// Spawn the lane fixture. The caller owns its session lifetime and Lane resource.
pub fn spawn(commands: &mut Commands, x_mm: i32) -> Lane {
    spawn_pair(commands, x_mm, true)
}

fn spawn_pair(commands: &mut Commands, x_mm: i32, pair_enabled: bool) -> Lane {
    let x_mm = x_mm.clamp(-LIMIT_MM, LIMIT_MM);
    let pair = if pair_enabled {
        physics3d::ActiveCollisionTypes::default()
            | physics3d::ActiveCollisionTypes::KINEMATIC_STATIC
    } else {
        physics3d::ActiveCollisionTypes::default()
    };
    let body = commands
        .spawn((
            physics3d::RigidBody::KinematicPositionBased,
            physics3d::Collider::cuboid(BODY_HALF_EXTENT_M, BODY_HALF_EXTENT_M, BODY_HALF_EXTENT_M),
            pair,
            Transform::from_xyz(metres(x_mm), 0.0, 0.0),
        ))
        .id();
    let sensor = commands
        .spawn((
            physics3d::RigidBody::Fixed,
            physics3d::Sensor,
            physics3d::Collider::cuboid(
                SENSOR_HALF_EXTENTS_M.x,
                SENSOR_HALF_EXTENTS_M.y,
                SENSOR_HALF_EXTENTS_M.z,
            ),
            pair,
            physics3d::ActiveEvents::COLLISION_EVENTS,
            Transform::from_xyz(metres(SENSOR_X_MM), 0.0, 0.0),
        ))
        .id();
    Lane {
        body,
        sensor,
        x_mm,
        pending: None,
        contact: Contact::default(),
        seed_overlap: false,
    }
}

fn metres(mm: i32) -> f32 {
    mm as f32 / 1_000.0
}

fn apply(lane: Option<ResMut<Lane>>, mut transforms: Query<&mut Transform>) {
    let Some(mut lane) = lane else { return };
    let Some(direction) = lane.pending.take() else {
        return;
    };
    let next = (lane.x_mm + direction * STEP_MM).clamp(-LIMIT_MM, LIMIT_MM);
    if next != lane.x_mm
        && let Ok(mut transform) = transforms.get_mut(lane.body)
    {
        transform.translation.x = metres(next);
        lane.x_mm = next;
    }
}

fn finish(
    lane: Option<ResMut<Lane>>,
    mut events: MessageReader<physics3d::CollisionEvent>,
    context: physics3d::ReadRapierContext,
) {
    let Some(mut lane) = lane else {
        events.clear();
        return;
    };
    let mut contact = Contact {
        overlapping: lane.contact.overlapping,
        ..default()
    };
    for event in events.read() {
        let (a, b, started) = match *event {
            physics3d::CollisionEvent::Started(a, b, _) => (a, b, true),
            physics3d::CollisionEvent::Stopped(a, b, _) => (a, b, false),
        };
        if !matches_pair(&lane, a, b) || started == contact.overlapping {
            continue;
        }
        contact.overlapping = started;
        contact.began |= started;
        contact.ended |= !started;
    }
    if std::mem::take(&mut lane.seed_overlap) {
        contact = Contact {
            overlapping: context
                .single()
                .ok()
                .and_then(|context| context.intersection_pair(lane.body, lane.sensor))
                .unwrap_or(false),
            ..default()
        };
    }
    lane.contact = contact;
}

fn matches_pair(lane: &Lane, a: Entity, b: Entity) -> bool {
    (a, b) == (lane.body, lane.sensor) || (a, b) == (lane.sensor, lane.body)
}

#[cfg(test)]
mod tests;
