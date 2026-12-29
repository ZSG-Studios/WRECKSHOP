use bevy::prelude::*;

use super::super::play::{Screen, ViewState};
use super::hud::ContactFlash;

// Matches the Stage 1 authority's lane geometry. The markers do not collide.
const LANE_END_M: i32 = 9;
const BODY_WIDTH: f32 = 0.05;
const SENSOR_WIDTH: f32 = 0.10;

#[derive(Component)]
pub struct LaneCamera;

#[derive(Component)]
pub(super) struct LaneFloor;

#[derive(Component)]
pub(super) struct Track;

#[derive(Component)]
pub(super) struct SharedBody;

#[derive(Component)]
pub(super) struct SensorCue;

fn block(
    mesh: &Handle<Mesh>,
    material: &Handle<StandardMaterial>,
    center: Vec3,
    size: Vec3,
) -> impl Bundle {
    (
        Mesh3d(mesh.clone()),
        MeshMaterial3d(material.clone()),
        Transform::from_translation(center).with_scale(size),
    )
}

pub(super) fn spawn(
    mut commands: Commands,
    mut meshes: ResMut<Assets<Mesh>>,
    mut materials: ResMut<Assets<StandardMaterial>>,
) {
    commands.insert_resource(ClearColor(Color::srgb_u8(10, 20, 32)));
    let cube = meshes.add(Cuboid::new(1.0, 1.0, 1.0));
    let floor = materials.add(StandardMaterial {
        base_color: Color::srgb_u8(46, 68, 90),
        unlit: true,
        ..default()
    });
    let road = materials.add(Color::srgb_u8(22, 38, 53));
    let lines = materials.add(Color::srgb_u8(124, 162, 185));
    let sensor = materials.add(Color::srgb_u8(255, 183, 75));
    let body = materials.add(Color::srgb_u8(96, 209, 254));
    let locator = materials.add(StandardMaterial {
        base_color: Color::srgb_u8(111, 223, 255),
        unlit: true,
        ..default()
    });
    let cue = materials.add(StandardMaterial {
        base_color: Color::srgb_u8(255, 222, 125),
        unlit: true,
        ..default()
    });

    commands.spawn((
        Name::new("Lane camera"),
        LaneCamera,
        Camera3d::default(),
        Projection::Perspective(PerspectiveProjection {
            fov: 52.0_f32.to_radians(),
            ..default()
        }),
        Transform::from_xyz(1.0, 7.0, 11.0).looking_at(Vec3::ZERO, Vec3::Y),
    ));
    commands.spawn((
        DirectionalLight {
            illuminance: 9_000.0,
            ..default()
        },
        Transform::from_xyz(-4.0, 8.0, 5.0).looking_at(Vec3::ZERO, Vec3::Y),
    ));
    commands.spawn((
        LaneFloor,
        block(
            &cube,
            &floor,
            Vec3::new(0.0, -0.19, 0.0),
            Vec3::new(26.0, 0.16, 12.0),
        ),
    ));

    commands
        .spawn((
            Name::new("Movement lane"),
            Track,
            Transform::IDENTITY,
            Visibility::Hidden,
        ))
        .with_children(|track| {
            track.spawn(block(
                &cube,
                &road,
                Vec3::new(0.0, -0.097, 0.0),
                Vec3::new(18.2, 0.02, 1.35),
            ));
            for side in [-1.0, 1.0] {
                track.spawn(block(
                    &cube,
                    &lines,
                    Vec3::new(0.0, -0.083, side * 0.59),
                    Vec3::new(18.0, 0.012, 0.035),
                ));
                for x in -LANE_END_M..=LANE_END_M {
                    let length = if x.abs() == LANE_END_M { 0.23 } else { 0.11 };
                    track.spawn(block(
                        &cube,
                        &lines,
                        Vec3::new(x as f32, -0.081, side * 0.49),
                        Vec3::new(0.04, 0.012, length),
                    ));
                }
            }
            for x in [-SENSOR_WIDTH * 0.5, SENSOR_WIDTH * 0.5] {
                track.spawn(block(
                    &cube,
                    &sensor,
                    Vec3::new(x, -0.078, 0.0),
                    Vec3::new(0.022, 0.014, 1.14),
                ));
            }
            for z in [-0.68, 0.68] {
                track.spawn(block(
                    &cube,
                    &sensor,
                    Vec3::new(0.0, 0.13, z),
                    Vec3::new(0.11, 0.40, 0.11),
                ));
            }
            track.spawn((
                block(
                    &cube,
                    &cue,
                    Vec3::new(0.0, 0.36, 0.0),
                    Vec3::new(0.12, 0.08, 1.46),
                ),
                SensorCue,
                Visibility::Hidden,
            ));
        });

    commands
        .spawn((
            Name::new("Confirmed shared body"),
            SharedBody,
            block(&cube, &body, Vec3::ZERO, Vec3::splat(BODY_WIDTH)),
            Visibility::Hidden,
        ))
        .with_child((
            // Cancel the cube's scale for a legible non-physical locator over it.
            Mesh3d(cube),
            MeshMaterial3d(locator),
            Transform::from_xyz(0.0, 0.24 / BODY_WIDTH, 0.0)
                .with_rotation(Quat::from_rotation_z(std::f32::consts::FRAC_PI_4))
                .with_scale(Vec3::splat(0.18 / BODY_WIDTH)),
        ));
}

pub(super) fn update(
    view: Res<ViewState>,
    flash: Res<ContactFlash>,
    mut camera: Single<&mut Transform, (With<LaneCamera>, Without<SharedBody>)>,
    mut body: Single<(&mut Transform, &mut Visibility), With<SharedBody>>,
    mut track: Single<&mut Visibility, (With<Track>, Without<SharedBody>, Without<SensorCue>)>,
    mut sensor: Single<&mut Visibility, (With<SensorCue>, Without<SharedBody>)>,
) {
    let moving = matches!(view.screen, Screen::Movement);
    track.set_if_neq(if moving {
        Visibility::Visible
    } else {
        Visibility::Hidden
    });
    let (transform, visibility) = &mut *body;
    visibility.set_if_neq(if moving && view.confirmed.is_some() {
        if transform.translation != view.position_m {
            transform.translation = view.position_m;
        }
        Visibility::Visible
    } else {
        Visibility::Hidden
    });
    sensor.set_if_neq(if moving && flash.active() {
        Visibility::Inherited
    } else {
        Visibility::Hidden
    });

    let yaw = view.camera_yaw;
    let pitch = view.camera_pitch.clamp(0.05, 1.52);
    let distance = view.camera_distance.max(0.5);
    let offset = Vec3::new(
        yaw.sin() * pitch.cos(),
        pitch.sin(),
        yaw.cos() * pitch.cos(),
    );
    camera
        .set_if_neq(Transform::from_translation(offset * distance).looking_at(Vec3::ZERO, Vec3::Y));
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shared::networking::ConfirmedState;
    use bevy::{
        app::TaskPoolPlugin, asset::AssetPlugin, camera::visibility::VisibilityPlugin,
        mesh::MeshPlugin, transform::TransformPlugin,
    };
    use std::time::Duration;

    #[derive(Default, Resource)]
    struct Changes {
        transforms: Vec<Entity>,
        visibility: Vec<Entity>,
    }

    fn observe_changes(
        transforms: Query<Entity, Changed<Transform>>,
        visibility: Query<Entity, Changed<Visibility>>,
        mut changes: ResMut<Changes>,
    ) {
        changes.transforms = transforms.iter().collect();
        changes.visibility = visibility.iter().collect();
    }

    fn assert_changes(app: &App, transforms: &[Entity], visibility: &[Entity]) {
        let changes = app.world().resource::<Changes>();
        assert_eq!(changes.transforms.len(), transforms.len(), "transforms");
        assert_eq!(changes.visibility.len(), visibility.len(), "visibility");
        for entity in transforms {
            assert!(changes.transforms.contains(entity), "transform: {entity:?}");
        }
        for entity in visibility {
            assert!(
                changes.visibility.contains(entity),
                "visibility: {entity:?}"
            );
        }
    }

    #[test]
    fn lane_marks_only_real_transform_and_visibility_changes() {
        let mut app = App::new();
        app.add_plugins((
            TaskPoolPlugin::default(),
            AssetPlugin::default(),
            MeshPlugin,
            TransformPlugin,
            VisibilityPlugin,
        ))
        .insert_resource(Time::<Real>::default())
        .insert_resource(ViewState {
            screen: Screen::Movement,
            position_m: Vec3::X,
            camera_yaw: 0.0,
            confirmed: Some(ConfirmedState {
                tick: 10,
                body_id: 1,
                position_mm: [1000, 0, 0],
                owner: None,
                revision: 1,
                contacts: 0,
            }),
            ..default()
        })
        .init_resource::<ContactFlash>()
        .init_resource::<Changes>()
        .add_systems(
            Update,
            (
                super::super::hud::update_contact_flash,
                update,
                observe_changes,
            )
                .chain(),
        );

        let camera = app
            .world_mut()
            .spawn((LaneCamera, Transform::IDENTITY))
            .id();
        let track = app
            .world_mut()
            .spawn((Track, Transform::IDENTITY, Visibility::Hidden))
            .id();
        let sensor = app
            .world_mut()
            .spawn((
                SensorCue,
                Transform::IDENTITY,
                Visibility::Hidden,
                ChildOf(track),
            ))
            .id();
        let body = app
            .world_mut()
            .spawn((
                SharedBody,
                Transform::from_scale(Vec3::splat(2.0)),
                Visibility::Hidden,
            ))
            .id();
        let locator = app
            .world_mut()
            .spawn((
                Transform::from_translation(Vec3::Y),
                Visibility::Inherited,
                ChildOf(body),
            ))
            .id();

        app.update(); // Prime the persistent queries past component additions.
        app.update();
        assert_changes(&app, &[], &[]);
        assert!(app.world().get::<InheritedVisibility>(track).unwrap().get());
        assert!(
            !app.world()
                .get::<InheritedVisibility>(sensor)
                .unwrap()
                .get()
        );

        app.world_mut()
            .resource_mut::<ViewState>()
            .confirmed
            .as_mut()
            .unwrap()
            .tick += 1;
        app.update();
        assert_changes(&app, &[], &[]);

        // Smallest representable increase from 1 m, without a confirmed-state change.
        let moved_x = f32::from_bits(1.0_f32.to_bits() + 1);
        app.world_mut().resource_mut::<ViewState>().position_m.x = moved_x;
        app.update();
        assert_changes(&app, &[body], &[]);
        assert_eq!(
            app.world().get::<Transform>(body).unwrap().scale,
            Vec3::splat(2.0)
        );
        assert_eq!(
            app.world()
                .get::<GlobalTransform>(locator)
                .unwrap()
                .translation(),
            Vec3::new(moved_x, 2.0, 0.0)
        );

        let old_camera = *app.world().get::<GlobalTransform>(camera).unwrap();
        app.world_mut().resource_mut::<ViewState>().camera_yaw = 0.25;
        app.update();
        assert_changes(&app, &[camera], &[]);
        let new_camera = app.world().get::<GlobalTransform>(camera).unwrap();
        assert!(new_camera.translation().x > old_camera.translation().x);
        assert_ne!(
            new_camera.compute_transform().rotation,
            old_camera.compute_transform().rotation
        );

        app.world_mut().resource_mut::<ViewState>().cue_id = Some(1);
        app.update();
        assert_changes(&app, &[], &[sensor]);
        assert_eq!(
            app.world().get::<Visibility>(sensor),
            Some(&Visibility::Inherited)
        );
        assert!(
            app.world()
                .get::<InheritedVisibility>(sensor)
                .unwrap()
                .get()
        );

        app.world_mut()
            .resource_mut::<Time<Real>>()
            .advance_by(Duration::from_secs(1));
        app.update();
        assert_changes(&app, &[], &[sensor]);
        assert!(
            !app.world()
                .get::<InheritedVisibility>(sensor)
                .unwrap()
                .get()
        );

        app.world_mut().resource_mut::<ViewState>().confirmed = None;
        app.update();
        assert_changes(&app, &[], &[body]);
        assert!(
            !app.world()
                .get::<InheritedVisibility>(locator)
                .unwrap()
                .get()
        );
        assert_eq!(
            app.world().get::<Transform>(body).unwrap().translation.x,
            moved_x
        );

        app.world_mut().resource_mut::<ViewState>().screen = Screen::Waiting;
        app.update();
        assert_changes(&app, &[], &[track]);
        assert!(!app.world().get::<InheritedVisibility>(track).unwrap().get());

        app.update();
        assert_changes(&app, &[], &[]);
    }
}
