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
    **track = if moving {
        Visibility::Visible
    } else {
        Visibility::Hidden
    };
    let (transform, visibility) = &mut *body;
    **visibility = if moving && view.confirmed.is_some() {
        transform.translation = view.position_m;
        Visibility::Visible
    } else {
        Visibility::Hidden
    };
    **sensor = if moving && flash.active() {
        Visibility::Inherited
    } else {
        Visibility::Hidden
    };

    let yaw = view.camera_yaw;
    let pitch = view.camera_pitch.clamp(0.05, 1.52);
    let distance = view.camera_distance.max(0.5);
    let offset = Vec3::new(
        yaw.sin() * pitch.cos(),
        pitch.sin(),
        yaw.cos() * pitch.cos(),
    );
    **camera = Transform::from_translation(offset * distance).looking_at(Vec3::ZERO, Vec3::Y);
}
