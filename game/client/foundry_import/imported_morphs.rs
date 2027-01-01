use std::{
    path::Path,
    time::{Duration, Instant},
};

use bevy::{
    app::{App, TaskPoolPlugin},
    asset::{
        AssetApp, AssetPlugin,
        io::{
            AssetSourceBuilder, AssetSourceId,
            memory::{Dir, MemoryAssetReader},
        },
    },
    gltf::GltfPlugin,
    mesh::MeshPlugin,
    prelude::AnimationClip,
    world_serialization::WorldSerializationPlugin,
};

use super::{Inventory, poll, request};

pub(super) fn import(path: &str, include_normals: bool) -> Result<Inventory, String> {
    let root = Dir::default();
    root.insert_asset(Path::new(path), triangle_glb(include_normals));
    let reader = MemoryAssetReader { root };
    let mut app = App::new();
    app.register_asset_source(
        AssetSourceId::Default,
        AssetSourceBuilder::new(move || Box::new(reader.clone())),
    )
    .add_plugins((
        TaskPoolPlugin::default(),
        AssetPlugin::default(),
        WorldSerializationPlugin,
        MeshPlugin,
        GltfPlugin::default(),
    ))
    .init_asset::<AnimationClip>();
    app.finish();
    app.cleanup();
    let server = app.world().resource::<bevy::prelude::AssetServer>();
    let uppercase_path = path.replace(".glb", ".GLB");
    assert_eq!(
        request(server, &uppercase_path).err(),
        Some(format!(
            "Expected a whole asset with lowercase .glb extension: {uppercase_path}"
        ))
    );
    let mut pending = request(server, path)?;
    assert_eq!(
        request(server, path).err(),
        Some(format!("Already tracked, use a fresh export path: {path}"))
    );
    let deadline = Instant::now() + Duration::from_secs(10);
    while Instant::now() < deadline {
        app.update();
        let world = app.world();
        let outcome = poll(
            world.resource(),
            &mut pending,
            world.resource(),
            world.resource(),
            world.resource(),
        );
        match outcome {
            Ok(None) => {}
            terminal => {
                assert_eq!(
                    poll(
                        world.resource(),
                        &mut pending,
                        world.resource(),
                        world.resource(),
                        world.resource(),
                    )
                    .err()
                    .as_deref(),
                    Some("Request already finished")
                );
                return terminal.map(|report| report.expect("terminal success has a report"));
            }
        }
        std::thread::sleep(Duration::from_millis(1));
    }
    Err(format!("GLB import timed out: {path}"))
}

fn triangle_glb(include_normals: bool) -> Vec<u8> {
    // Positions, normals and two delta accessors occupy four 36-byte ranges.
    let mut bin = Vec::new();
    for values in [
        [0.0_f32, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
        [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
        [0.0, 0.0, 0.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.3, 0.0, 0.0, 0.0],
    ] {
        for value in values {
            bin.extend(value.to_le_bytes());
        }
    }
    // Cyclic indices preserve winding while changing the original vertex order.
    for index in [1_u16, 2, 0] {
        bin.extend(index.to_le_bytes());
    }
    bin.extend([0, 0]);

    let attributes = if include_normals {
        r#""POSITION":0,"NORMAL":1"#
    } else {
        r#""POSITION":0"#
    };
    let mut json = r#"{
        "asset":{"version":"2.0"},
        "scene":0,
        "scenes":[{"name":"Stock","nodes":[0]}],
        "nodes":[{"name":"Panel","mesh":0}],
        "meshes":[{"name":"PanelMesh","weights":[0,0],"extras":{"targetNames":["Flex","Twist"]},
                   "primitives":[{"attributes":{ATTRIBUTES},"indices":4,
                                   "targets":[{"POSITION":2},{"POSITION":3}]}]}],
        "buffers":[{"byteLength":150}],
        "bufferViews":[
            {"buffer":0,"byteOffset":0,"byteLength":36},
            {"buffer":0,"byteOffset":36,"byteLength":36},
            {"buffer":0,"byteOffset":72,"byteLength":36},
            {"buffer":0,"byteOffset":108,"byteLength":36},
            {"buffer":0,"byteOffset":144,"byteLength":6}
        ],
        "accessors":[
            {"bufferView":0,"componentType":5126,"count":3,"type":"VEC3","min":[0,0,0],"max":[1,1,0]},
            {"bufferView":1,"componentType":5126,"count":3,"type":"VEC3"},
            {"bufferView":2,"componentType":5126,"count":3,"type":"VEC3","min":[0,0,0],"max":[0,0,0.2]},
            {"bufferView":3,"componentType":5126,"count":3,"type":"VEC3","min":[0,0,0],"max":[0,0,0.3]},
            {"bufferView":4,"componentType":5123,"count":3,"type":"SCALAR"}
        ]
    }"#
    .replace("ATTRIBUTES", attributes)
    .into_bytes();
    json.resize(json.len().next_multiple_of(4), b' ');

    let mut glb = Vec::new();
    glb.extend(b"glTF");
    glb.extend(2_u32.to_le_bytes());
    glb.extend(((28 + json.len() + bin.len()) as u32).to_le_bytes());
    glb.extend((json.len() as u32).to_le_bytes());
    glb.extend(b"JSON");
    glb.extend(json);
    glb.extend((bin.len() as u32).to_le_bytes());
    glb.extend(b"BIN\0");
    glb.extend(bin);
    glb
}
