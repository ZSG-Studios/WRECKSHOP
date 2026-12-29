use bevy::{ecs::system::RunSystemOnce, prelude::*};

const SPEED_MPS: f32 = 0.6;
const STEP_SECONDS: f32 = 1.0 / 60.0;
const MAX_X_METRES: f32 = 128.0;
const VELOCITY_TOLERANCE: f32 = 0.000_01;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum ProbeError {
    Disabled,
    AlreadyArmed,
    MissingContext,
    UnsupportedContextLayout,
    InactiveContext,
    WrongTimestep,
    MissingProbe,
    PendingRigidBodies,
    BackendInitFailed,
    BackendBodyMissing,
    InvalidProbeState,
    OutOfBounds,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct ProbeSample {
    pub(crate) context_entity: u64,
    pub(crate) probe_entity: u64,
    pub(crate) body_handle: [u32; 2],
    pub(crate) x_metres: f32,
    pub(crate) last_reported_substeps: u64,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct ProbeSnapshot {
    pub(crate) two_d: ProbeSample,
    pub(crate) three_d: ProbeSample,
}

#[derive(Component)]
struct ProbeMarker;

#[derive(Resource)]
struct ArmedOnce;

struct Probe {
    context: Entity,
    entity: Entity,
}

pub(crate) struct ProbeCapture {
    two_d: Probe,
    three_d: Probe,
}

impl ProbeCapture {
    // The PF10 debug observer owns this opt-in call and the capture lifetime.
    pub(crate) fn arm(world: &mut World) -> Result<Self, ProbeError> {
        if !cfg!(debug_assertions) {
            return Err(ProbeError::Disabled);
        }
        if world.contains_resource::<ArmedOnce>() {
            return Err(ProbeError::AlreadyArmed);
        }

        // Validate both contexts before creating either entity.
        let context_2d = two_d::active_default(world)?;
        let context_3d = three_d::active_default(world)?;
        let capture = Self {
            two_d: two_d::spawn(world, context_2d),
            three_d: three_d::spawn(world, context_3d),
        };
        world.insert_resource(ArmedOnce);
        if let Err(error) = capture.initialize(world) {
            capture.disarm(world);
            return Err(error);
        }
        Ok(capture)
    }

    fn initialize(&self, world: &mut World) -> Result<(), ProbeError> {
        // The public initializer visits every body pending registration.
        // Check both dimensions before running either initializer.
        two_d::require_only_pending(world, &self.two_d)?;
        three_d::require_only_pending(world, &self.three_d)?;
        two_d::initialize_backend(world, &self.two_d)?;
        three_d::initialize_backend(world, &self.three_d)?;
        self.snapshot(world)?;
        Ok(())
    }

    pub(crate) fn sample_2d(&self, world: &World) -> Result<ProbeSample, ProbeError> {
        two_d::sample(world, &self.two_d)
    }

    pub(crate) fn sample_3d(&self, world: &World) -> Result<ProbeSample, ProbeError> {
        three_d::sample(world, &self.three_d)
    }

    pub(crate) fn snapshot(&self, world: &World) -> Result<ProbeSnapshot, ProbeError> {
        Ok(ProbeSnapshot {
            two_d: self.sample_2d(world)?,
            three_d: self.sample_3d(world)?,
        })
    }

    // End measurement before invoking this. A world cannot re-arm a new pair.
    pub(crate) fn disarm(self, world: &mut World) {
        for probe in [self.two_d, self.three_d] {
            if world.get::<ProbeMarker>(probe.entity).is_some() {
                world.despawn(probe.entity);
            }
        }
    }
}

// Keep layouts and integrity checks identical for the two Rapier type families.
macro_rules! dimension {
    ($module:ident, $crate_name:ident, $vector:ident, $angular_zero:expr) => {
        mod $module {
            use super::*;
            use $crate_name::prelude as rapier;

            pub(super) fn active_default(world: &World) -> Result<Entity, ProbeError> {
                let mut query = world
                    .try_query::<(Entity, Has<rapier::DefaultRapierContext>, &rapier::RapierContextSimulation)>()
                    .ok_or(ProbeError::MissingContext)?;
                let mut contexts = query.iter(world);
                let (entity, is_default, simulation) =
                    contexts.next().ok_or(ProbeError::MissingContext)?;
                if !is_default || contexts.next().is_some() {
                    return Err(ProbeError::UnsupportedContextLayout);
                }

                let config = world
                    .get::<rapier::RapierConfiguration>(entity)
                    .ok_or(ProbeError::MissingContext)?;
                if !config.physics_pipeline_active
                    || !matches!(config.simulation_mode, rapier::SimulationMode::Full)
                {
                    return Err(ProbeError::InactiveContext);
                }
                if !matches!(
                    world.get_resource::<rapier::TimestepMode>(),
                    Some(rapier::TimestepMode::Fixed { dt, substeps: 1 }) if *dt == STEP_SECONDS
                ) || simulation.integration_parameters.dt != STEP_SECONDS
                {
                    return Err(ProbeError::WrongTimestep);
                }
                Ok(entity)
            }

            pub(super) fn spawn(world: &mut World, context: Entity) -> Probe {
                let entity = world
                    .spawn((
                        ProbeMarker,
                        rapier::RapierContextEntityLink(context),
                        rapier::RigidBody::Dynamic,
                        rapier::AdditionalMassProperties::Mass(1.0),
                        rapier::Velocity::linear($vector::X * SPEED_MPS),
                        rapier::GravityScale(0.0),
                        rapier::Sleeping::disabled(),
                        rapier::Damping::default(),
                        Transform::default(),
                    ))
                    .id();
                Probe { context, entity }
            }

            pub(super) fn require_only_pending(
                world: &mut World,
                probe: &Probe,
            ) -> Result<(), ProbeError> {
                let mut pending = world.query_filtered::<
                    Entity,
                    (With<rapier::RigidBody>, Without<rapier::RapierRigidBodyHandle>),
                >();
                if !pending.iter(world).eq(std::iter::once(probe.entity)) {
                    return Err(ProbeError::PendingRigidBodies);
                }
                Ok(())
            }

            pub(super) fn initialize_backend(
                world: &mut World,
                probe: &Probe,
            ) -> Result<(), ProbeError> {
                world
                    .run_system_once($crate_name::plugin::systems::init_rigid_bodies)
                    .map_err(|_| ProbeError::BackendInitFailed)?;

                // A colliderless body has no collider setup to finalize its mass.
                // Finalize this probe only, without running SyncBackend or StepSimulation.
                let mut contexts =
                    world.query::<(&mut rapier::RapierRigidBodySet, &rapier::RapierContextColliders)>();
                let (mut bodies, colliders) = contexts
                    .get_mut(world, probe.context)
                    .map_err(|_| ProbeError::MissingContext)?;
                let &handle = bodies
                    .entity2body()
                    .get(&probe.entity)
                    .ok_or(ProbeError::BackendBodyMissing)?;
                let body = bodies
                    .bodies
                    .get_mut(handle)
                    .ok_or(ProbeError::BackendBodyMissing)?;
                body.recompute_mass_properties_from_colliders(&colliders.colliders);
                Ok(())
            }

            pub(super) fn sample(world: &World, probe: &Probe) -> Result<ProbeSample, ProbeError> {
                if active_default(world)? != probe.context {
                    return Err(ProbeError::UnsupportedContextLayout);
                }
                if world.get::<ProbeMarker>(probe.entity).is_none()
                    || !matches!(
                        world.get::<rapier::RapierContextEntityLink>(probe.entity),
                        Some(link) if link.0 == probe.context
                    )
                {
                    return Err(ProbeError::MissingProbe);
                }

                let bodies = world
                    .get::<rapier::RapierRigidBodySet>(probe.context)
                    .ok_or(ProbeError::MissingContext)?;
                let &handle = bodies
                    .entity2body()
                    .get(&probe.entity)
                    .ok_or(ProbeError::BackendBodyMissing)?;
                let body = bodies
                    .bodies
                    .get(handle)
                    .ok_or(ProbeError::BackendBodyMissing)?;
                let position = body.translation();
                let velocity_error = (body.linvel() - $vector::X * SPEED_MPS).length_squared();
                if !body.is_enabled()
                    || !body.is_dynamic()
                    || body.is_sleeping()
                    || !body.colliders().is_empty()
                    || body.mass() != 1.0
                    || body.gravity_scale() != 0.0
                    || body.linear_damping() != 0.0
                    || body.angular_damping() != 0.0
                    || body.angvel() != $angular_zero
                    || !velocity_error.is_finite()
                    || velocity_error > VELOCITY_TOLERANCE * VELOCITY_TOLERANCE
                    || !position.is_finite()
                    || position != $vector::X * position.x
                {
                    return Err(ProbeError::InvalidProbeState);
                }
                if position.x.abs() > MAX_X_METRES {
                    return Err(ProbeError::OutOfBounds);
                }

                let simulation = world
                    .get::<rapier::RapierContextSimulation>(probe.context)
                    .ok_or(ProbeError::MissingContext)?;
                let (index, generation) = handle.into_raw_parts();
                Ok(ProbeSample {
                    context_entity: probe.context.to_bits(),
                    probe_entity: probe.entity.to_bits(),
                    body_handle: [index, generation],
                    x_metres: position.x,
                    last_reported_substeps: simulation.step_stats().num_steps as u64,
                })
            }
        }
    };
}

dimension!(two_d, bevy_rapier2d, Vec2, 0.0);
dimension!(three_d, bevy_rapier3d, Vec3, Vec3::ZERO);

#[cfg(all(test, debug_assertions))]
pub(in crate::server) fn assert_unarmed_probe_absent(world: &mut World) {
    use bevy_rapier2d::prelude as p2;
    use bevy_rapier3d::prelude as p3;

    let context_2d = two_d::active_default(world).unwrap();
    let context_3d = three_d::active_default(world).unwrap();
    let two = world.get::<p2::RapierRigidBodySet>(context_2d).unwrap();
    let three = world.get::<p3::RapierRigidBodySet>(context_3d).unwrap();
    assert!(two.bodies.is_empty() && two.entity2body().is_empty());
    assert!(three.bodies.is_empty() && three.entity2body().is_empty());
    assert_eq!(
        world
            .query_filtered::<Entity, With<ProbeMarker>>()
            .iter(world)
            .count(),
        0
    );
}

#[cfg(all(test, debug_assertions))]
mod tests {
    use super::*;
    use crate::server::sessions::SessionState;
    use bevy::time::TimeUpdateStrategy;
    use bevy_rapier2d::prelude as p2;
    use bevy_rapier3d::prelude as p3;
    use lightyear::core::timeline::LocalTimeline;
    use std::time::Duration;

    fn idle_authority() -> App {
        let mut app = crate::server::app(crate::runtime::addon_host::Selection {
            experience: "movement".into(),
            mode: Some("movement".into()),
            client: Vec::new(),
            server: Vec::new(),
        });
        app.finish();
        app.cleanup();
        app.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO));
        app.update();
        app
    }

    #[test]
    fn startup_probe_refusal_cleans_up_without_touching_pending_body() {
        let mut blocked = idle_authority();
        let world = blocked.world_mut();
        let context_2d = two_d::active_default(world).unwrap();
        let context_3d = three_d::active_default(world).unwrap();
        let unrelated = world
            .spawn((p2::RigidBody::Dynamic, Transform::default()))
            .id();
        assert_eq!(
            ProbeCapture::arm(world).err(),
            Some(ProbeError::PendingRigidBodies)
        );
        assert!(world.get::<p2::RigidBody>(unrelated).is_some());
        assert!(world.get::<p2::RapierRigidBodyHandle>(unrelated).is_none());
        let two = world.get::<p2::RapierRigidBodySet>(context_2d).unwrap();
        let three = world.get::<p3::RapierRigidBodySet>(context_3d).unwrap();
        assert!(two.bodies.is_empty() && two.entity2body().is_empty());
        assert!(three.bodies.is_empty() && three.entity2body().is_empty());
        assert_eq!(
            world
                .query_filtered::<Entity, With<ProbeMarker>>()
                .iter(world)
                .count(),
            0
        );

        let mut partial = idle_authority();
        let world = partial.world_mut();
        let context_2d = two_d::active_default(world).unwrap();
        let context_3d = three_d::active_default(world).unwrap();
        // The 2D body can initialize, but 3D mass finalization needs this component.
        // Restore it before any app update so ordinary Rapier cleanup can run.
        let colliders = world
            .entity_mut(context_3d)
            .take::<p3::RapierContextColliders>()
            .unwrap();
        assert_eq!(
            ProbeCapture::arm(world).err(),
            Some(ProbeError::MissingContext)
        );
        world.entity_mut(context_3d).insert(colliders);
        assert_eq!(
            world
                .query_filtered::<Entity, With<ProbeMarker>>()
                .iter(world)
                .count(),
            0
        );
        let two = world.get::<p2::RapierRigidBodySet>(context_2d).unwrap();
        let three = world.get::<p3::RapierRigidBodySet>(context_3d).unwrap();
        assert_eq!((two.bodies.len(), two.entity2body().len()), (1, 1));
        assert_eq!((three.bodies.len(), three.entity2body().len()), (1, 1));
        let (&entity_2d, &handle_2d) = two.entity2body().iter().next().unwrap();
        let (&entity_3d, &handle_3d) = three.entity2body().iter().next().unwrap();
        assert_eq!(
            two.bodies.get(handle_2d).unwrap().user_data,
            u128::from(entity_2d.to_bits())
        );
        assert_eq!(
            three.bodies.get(handle_3d).unwrap().user_data,
            u128::from(entity_3d.to_bits())
        );
        let timeline = world.resource::<LocalTimeline>().tick().0;

        // The real PostUpdate removal path must clear backend state even
        // while Idle, before any subsequent fixed visit is possible.
        partial.update();
        let world = partial.world();
        assert_eq!(
            *world.resource::<State<SessionState>>().get(),
            SessionState::Idle
        );
        assert_eq!(world.resource::<LocalTimeline>().tick().0, timeline);
        assert_eq!(world.resource::<super::super::Tick>().committed(), 0);
        let two = world.get::<p2::RapierRigidBodySet>(context_2d).unwrap();
        let three = world.get::<p3::RapierRigidBodySet>(context_3d).unwrap();
        assert!(two.bodies.is_empty() && two.entity2body().is_empty());
        assert!(three.bodies.is_empty() && three.entity2body().is_empty());
    }
}
