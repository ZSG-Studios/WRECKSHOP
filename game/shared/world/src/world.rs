use std::{error::Error, fmt};

use bevy_app::App;
use bevy_ecs::{
    component::Component,
    entity::Entity,
    hierarchy::{ChildOf, Children},
    system::SystemState,
};
use bevy_transform::{
    TransformPlugin,
    components::{GlobalTransform, Transform},
    helper::TransformHelper,
};

use crate::{
    Epoch, Handle, HandleField, Kind, ObjectId, ObjectRecord, Owner, Realm, Snapshot,
    SnapshotError, WorldId,
    registry::{Record, Registry},
    snapshot::is_valid,
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum WorldError {
    Stale(HandleField),
    UnknownId(ObjectId),
    DuplicateId(ObjectId),
    InvalidTransform(ObjectId),
    Cycle { child: ObjectId, parent: ObjectId },
    NotAttached(ObjectId),
    HasChildren(ObjectId),
    InvalidSnapshot(SnapshotError),
    EpochExhausted,
}

impl fmt::Display for WorldError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Stale(field) => write!(f, "stale handle: {field:?} does not match"),
            Self::UnknownId(id) => write!(f, "no object {id}"),
            Self::DuplicateId(id) => write!(f, "object {id} already exists"),
            Self::InvalidTransform(id) => write!(f, "object {id} has an invalid transform"),
            Self::Cycle { child, parent } => {
                write!(f, "object {child} cannot be placed under {parent}: cycle")
            }
            Self::NotAttached(id) => write!(f, "object {id} has no parent"),
            Self::HasChildren(id) => write!(f, "object {id} still has children"),
            Self::InvalidSnapshot(error) => write!(f, "invalid snapshot: {error:?}"),
            Self::EpochExhausted => f.write_str("no world epoch is left in this process"),
        }
    }
}

impl Error for WorldError {}

/// A committed change. A refused operation adds none.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum WorldEvent {
    Created {
        id: ObjectId,
        parent: Option<ObjectId>,
    },
    Reparented {
        id: ObjectId,
        parent: ObjectId,
    },
    Detached {
        id: ObjectId,
        from: ObjectId,
    },
    Moved {
        id: ObjectId,
    },
    Destroyed {
        id: ObjectId,
    },
}

pub struct ObjectSpec {
    pub id: ObjectId,
    pub kind: Kind,
    pub owner: Owner,
    pub parent: Option<Handle>,
    pub local: Transform,
}

/// Leads from a Bevy entity, such as a parent, back to its persistent ID.
#[derive(Component)]
struct Identity(ObjectId);

/// How far a detached axis may move, as a share of its length: 0.01 mm at 1 m.
/// `f32` rounding stayed below 3e-6 in simulated random chains 128 parents deep.
const POSE_TOLERANCE: f32 = 1e-5;

/// Every operation checks its whole request before it changes anything.
pub struct ObjectWorld {
    id: WorldId,
    app: App,
    registry: Registry,
    events: Vec<WorldEvent>,
}

impl ObjectWorld {
    pub fn new(id: WorldId, realm: Realm) -> Result<Self, WorldError> {
        let epoch = Epoch::fresh().ok_or(WorldError::EpochExhausted)?;
        let mut app = App::new();
        app.add_plugins(TransformPlugin);
        app.finish();
        app.cleanup();
        Ok(Self {
            id,
            app,
            registry: Registry::new(epoch, realm),
            events: Vec::new(),
        })
    }

    /// Rebuilds a snapshot under a new epoch, with an empty event log.
    pub fn restore(snapshot: &Snapshot, realm: Realm) -> Result<Self, WorldError> {
        snapshot.validate().map_err(WorldError::InvalidSnapshot)?;
        let mut world = Self::new(snapshot.world, realm)?;
        for object in &snapshot.objects {
            world.insert(object.id, object.kind, object.owner, object.local);
        }
        for object in &snapshot.objects {
            if let Some(parent) = object.parent {
                let child = world.registry.resolve(world.resolve(object.id)?)?;
                let parent = world.registry.resolve(world.resolve(parent)?)?;
                world.attach(child.entity, parent.entity);
            }
        }
        Ok(world)
    }

    pub fn id(&self) -> WorldId {
        self.id
    }

    pub fn realm(&self) -> Realm {
        self.registry.realm()
    }

    pub fn events(&self) -> &[WorldEvent] {
        &self.events
    }

    pub fn resolve(&self, id: ObjectId) -> Result<Handle, WorldError> {
        self.registry.find(id).ok_or(WorldError::UnknownId(id))
    }

    pub fn create(&mut self, spec: ObjectSpec) -> Result<Handle, WorldError> {
        if self.registry.contains(spec.id) {
            return Err(WorldError::DuplicateId(spec.id));
        }
        if !is_valid(&spec.local) {
            return Err(WorldError::InvalidTransform(spec.id));
        }
        let parent = spec
            .parent
            .map(|parent| self.registry.resolve(parent))
            .transpose()?;

        let (handle, entity) = self.insert(spec.id, spec.kind, spec.owner, spec.local);
        if let Some(parent) = parent {
            self.attach(entity, parent.entity);
        }
        self.events.push(WorldEvent::Created {
            id: spec.id,
            parent: parent.map(|parent| parent.id),
        });
        Ok(handle)
    }

    /// Moves an object under a new parent and keeps its local transform.
    pub fn reparent(&mut self, child: Handle, parent: Handle) -> Result<(), WorldError> {
        let child = self.registry.resolve(child)?;
        let parent = self.registry.resolve(parent)?;
        // Bevy accepts longer cycles, and its ancestor walks then never end.
        let mut ancestor = Some(parent.entity);
        while let Some(entity) = ancestor {
            if entity == child.entity {
                return Err(WorldError::Cycle {
                    child: child.id,
                    parent: parent.id,
                });
            }
            ancestor = self.parent_entity(entity);
        }

        self.attach(child.entity, parent.entity);
        self.events.push(WorldEvent::Reparented {
            id: child.id,
            parent: parent.id,
        });
        Ok(())
    }

    /// Removes the parent and keeps the world pose. Refuses a pose that no valid
    /// transform can hold, such as one under a zero-scale parent or one sheared
    /// by a parent with unequal scales.
    pub fn detach(&mut self, child: Handle) -> Result<(), WorldError> {
        let child = self.registry.resolve(child)?;
        let from = self
            .parent_id(child.entity)
            .ok_or(WorldError::NotAttached(child.id))?;

        let pose = self.current_pose(child.entity);
        let local = pose.compute_transform();
        if !is_valid(&local) || !keeps_axes(&local, &pose) {
            return Err(WorldError::InvalidTransform(child.id));
        }

        self.app
            .world_mut()
            .entity_mut(child.entity)
            .remove::<ChildOf>()
            .insert(local);
        self.events
            .push(WorldEvent::Detached { id: child.id, from });
        Ok(())
    }

    /// Sets the position relative to the parent, in metres.
    pub fn move_to(&mut self, object: Handle, position: [f32; 3]) -> Result<(), WorldError> {
        let object = self.registry.resolve(object)?;
        let mut local = *self.local_transform(object.entity);
        local.translation = position.into();
        if !is_valid(&local) {
            return Err(WorldError::InvalidTransform(object.id));
        }

        self.app.world_mut().entity_mut(object.entity).insert(local);
        self.events.push(WorldEvent::Moved { id: object.id });
        Ok(())
    }

    /// Refuses an object that still has children. Bevy would despawn them too.
    pub fn destroy(&mut self, object: Handle) -> Result<(), WorldError> {
        let record = self.registry.resolve(object)?;
        let children = self.app.world().get::<Children>(record.entity);
        if children.is_some_and(|children| !children.is_empty()) {
            return Err(WorldError::HasChildren(record.id));
        }

        self.registry.remove(object)?;
        self.app.world_mut().despawn(record.entity);
        self.events.push(WorldEvent::Destroyed { id: record.id });
        Ok(())
    }

    /// Runs Bevy's schedules once, which brings every world pose up to date.
    pub fn update(&mut self) {
        self.app.update();
    }

    /// World pose as of the last [`update`](Self::update).
    pub fn pose(&self, object: Handle) -> Result<GlobalTransform, WorldError> {
        let object = self.registry.resolve(object)?;
        Ok(*self.propagated_pose(object.entity))
    }

    pub fn local(&self, object: Handle) -> Result<Transform, WorldError> {
        let object = self.registry.resolve(object)?;
        Ok(*self.local_transform(object.entity))
    }

    pub fn parent(&self, object: Handle) -> Result<Option<ObjectId>, WorldError> {
        let object = self.registry.resolve(object)?;
        Ok(self.parent_id(object.entity))
    }

    /// Objects in ID order, with no handle or other value tied to this process.
    pub fn snapshot(&self) -> Snapshot {
        Snapshot {
            world: self.id,
            objects: self.records().map(|(record, _)| record).collect(),
        }
    }

    pub(crate) fn records(&self) -> impl Iterator<Item = (ObjectRecord, GlobalTransform)> {
        self.registry.records().map(|record| {
            let object = ObjectRecord {
                id: record.id,
                kind: record.kind,
                owner: record.owner,
                parent: self.parent_id(record.entity),
                local: *self.local_transform(record.entity),
            };
            (object, *self.propagated_pose(record.entity))
        })
    }

    fn insert(
        &mut self,
        id: ObjectId,
        kind: Kind,
        owner: Owner,
        local: Transform,
    ) -> (Handle, Entity) {
        let entity = self.app.world_mut().spawn((Identity(id), local)).id();
        let handle = self.registry.insert(Record {
            id,
            kind,
            owner,
            entity,
        });
        (handle, entity)
    }

    fn attach(&mut self, child: Entity, parent: Entity) {
        self.app
            .world_mut()
            .entity_mut(child)
            .insert(ChildOf(parent));
    }

    fn parent_entity(&self, entity: Entity) -> Option<Entity> {
        self.app.world().get::<ChildOf>(entity).map(ChildOf::parent)
    }

    fn parent_id(&self, entity: Entity) -> Option<ObjectId> {
        let parent = self.parent_entity(entity)?;
        self.app.world().get::<Identity>(parent).map(|id| id.0)
    }

    fn local_transform(&self, entity: Entity) -> &Transform {
        self.app
            .world()
            .get(entity)
            .expect("every object has a transform")
    }

    fn propagated_pose(&self, entity: Entity) -> &GlobalTransform {
        self.app
            .world()
            .get(entity)
            .expect("Bevy adds a world pose to every transform")
    }

    /// World pose from the current local transforms, without waiting for an update.
    fn current_pose(&mut self, entity: Entity) -> GlobalTransform {
        let world = self.app.world_mut();
        let mut state = SystemState::<TransformHelper>::new(world);
        state
            .get(world)
            .expect("transform queries are always available")
            .compute_global_transform(entity)
            .expect("every object and ancestor has a transform")
    }
}

/// Whether `local` alone gives the axes of `pose`. Its position is always a copy.
fn keeps_axes(local: &Transform, pose: &GlobalTransform) -> bool {
    let rebuilt = local.compute_affine().matrix3;
    let pose = pose.affine().matrix3;
    [
        (rebuilt.x_axis, pose.x_axis),
        (rebuilt.y_axis, pose.y_axis),
        (rebuilt.z_axis, pose.z_axis),
    ]
    .into_iter()
    .all(|(rebuilt, axis)| rebuilt.abs_diff_eq(axis, POSE_TOLERANCE * axis.length()))
}

#[cfg(test)]
mod tests {
    use std::{
        num::NonZero,
        sync::{
            Arc,
            atomic::{AtomicUsize, Ordering},
        },
    };

    use bevy_ecs::resource::Resource;
    use bevy_tasks::TaskPoolBuilder;

    use super::*;

    #[derive(Resource)]
    struct DropMarker(Arc<AtomicUsize>);

    impl Drop for DropMarker {
        fn drop(&mut self) {
            self.0.fetch_add(1, Ordering::Relaxed);
        }
    }

    #[test]
    fn w17_shutdown_joins_threads_and_drops_the_world_once() {
        for threads in [1, 4] {
            let started = Arc::new(AtomicUsize::new(0));
            let stopped = Arc::new(AtomicUsize::new(0));
            let (start, stop) = (Arc::clone(&started), Arc::clone(&stopped));
            let pool = TaskPoolBuilder::new()
                .num_threads(threads)
                .on_thread_spawn(move || {
                    start.fetch_add(1, Ordering::Relaxed);
                })
                .on_thread_destroy(move || {
                    stop.fetch_add(1, Ordering::Relaxed);
                })
                .build();
            let results = crate::run_jobs(&pool, (0..8).map(|job| async move { job * 2 }));
            assert_eq!(results, [0, 2, 4, 6, 8, 10, 12, 14]);
            assert_eq!(stopped.load(Ordering::Relaxed), 0);
            drop(pool);
            assert_eq!(started.load(Ordering::Relaxed), threads);
            assert_eq!(stopped.load(Ordering::Relaxed), threads);
        }

        crate::start_compute_workers(NonZero::new(4).unwrap());
        let dropped = Arc::new(AtomicUsize::new(0));
        let mut world = ObjectWorld::new(WorldId(NonZero::<u64>::MIN), Realm::Server).unwrap();
        world
            .app
            .world_mut()
            .insert_resource(DropMarker(Arc::clone(&dropped)));
        world.update();
        assert_eq!(dropped.load(Ordering::Relaxed), 0);
        drop(world);
        assert_eq!(dropped.load(Ordering::Relaxed), 1);
    }
}
