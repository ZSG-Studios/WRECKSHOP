//! One-shot inventory of a trusted Foundry stock asset in the Bevy client.
use bevy::{
    asset::{DependencyLoadState, LoadState, RecursiveDependencyLoadState, RenderAssetUsages},
    gltf::{Gltf, GltfLoaderSettings},
    prelude::{AnimationClip, AssetServer, Assets, Handle, Mesh},
};

pub fn request(server: &AssetServer, path: &str) -> Handle<Gltf> {
    server
        .load_builder()
        .with_settings(|s: &mut GltfLoaderSettings| {
            s.include_source = true;
            s.load_meshes = RenderAssetUsages::all();
        })
        .load(path.to_owned())
}

#[derive(Debug, Default)]
pub struct Inventory {
    pub entries: Vec<String>,
    pub warnings: Vec<String>,
}

/// Poll in Update while holding the handle. Stop on either a report or an error.
pub fn poll(
    server: &AssetServer,
    handle: &Handle<Gltf>,
    models: &Assets<Gltf>,
    meshes: &Assets<Mesh>,
    clips: &Assets<AnimationClip>,
) -> Result<Option<Inventory>, String> {
    use DependencyLoadState as Direct;
    use RecursiveDependencyLoadState as Recursive;
    match server.get_load_states(handle.id()) {
        Some((LoadState::Failed(e), _, _))
        | Some((_, Direct::Failed(e), _))
        | Some((_, _, Recursive::Failed(e))) => return Err(e.to_string()),
        Some((LoadState::Loaded, Direct::Loaded, Recursive::Loaded)) => {}
        None => return Err("Untracked stock asset".into()),
        _ => return Ok(None),
    }
    let model = models.get(handle).ok_or("Missing loaded GLB")?;
    let source = model
        .source
        .as_ref()
        .ok_or("Load with include_source first")?;
    let mut report = Inventory::default();
    let rows = &mut report.entries;
    let warnings = &mut report.warnings;
    for ext in source.extensions_used() {
        let required = source.extensions_required().any(|name| name == ext);
        warnings.push(format!(
            "Extension outside stock profile: {ext} required={required}"
        ));
    }
    if model.scenes.is_empty() {
        warnings.push("No scene to instantiate".into());
    }
    // Source indices preserve duplicate and absent names that a name map loses.
    for scene in source.scenes() {
        let roots: Vec<_> = scene.nodes().map(|node| node.index()).collect();
        rows.push(format!(
            "scene {} {:?} roots={roots:?}",
            scene.index(),
            scene.name()
        ));
    }
    for node in source.nodes() {
        let i = node.index();
        let n = model
            .nodes
            .get(i)
            .ok_or_else(|| format!("Missing node {i}"))?;
        rows.push(format!(
            "node {i} {:?} children={:?} mesh={:?} skin={:?}",
            node.name(),
            n.children,
            n.mesh,
            n.skin
        ));
        if node.name().is_some_and(|name| name != n.name.as_str()) {
            warnings.push(format!("Node {i} imported as {:?}", n.name));
        }
    }
    for (i, material) in source.materials().enumerate() {
        let m = model
            .materials
            .get(i)
            .ok_or_else(|| format!("Missing material {i}"))?;
        rows.push(format!(
            "material {i} {:?} metallic={} roughness={}",
            material.name(),
            m.metallic,
            m.perceptual_roughness
        ));
    }
    for skin in source.skins() {
        let i = skin.index();
        let s = model
            .skins
            .get(i)
            .ok_or_else(|| format!("Missing skin {i}"))?;
        rows.push(format!("skin {i} {:?} joints={:?}", skin.name(), s.joints));
    }
    for mesh in source.meshes() {
        let i = mesh.index();
        let m = model
            .meshes
            .get(i)
            .ok_or_else(|| format!("Missing mesh {i}"))?;
        rows.push(format!("mesh {i} {:?}", mesh.name()));
        for (j, primitive) in mesh.primitives().enumerate() {
            let p = m
                .primitives
                .get(j)
                .ok_or_else(|| format!("Missing primitive {i}/{j}"))?;
            let data = meshes
                .get(&p.mesh)
                .ok_or_else(|| format!("Missing mesh data {i}/{j}"))?;
            let expected = primitive.morph_targets().count();
            let names = data
                .try_morph_target_names()
                .map_err(|e| format!("{i}/{j}: {e:?}"))?;
            let access_error = |e| format!("Morph data {i}/{j}: {e:?}");
            let loaded = if data.try_has_morph_targets().map_err(access_error)? {
                data.try_morph_targets().map_err(access_error)?.len()
            } else {
                0
            };
            rows.push(format!(
                "primitive {i}/{j} material={:?} morphs={loaded}/{expected}",
                p.material
            ));
            if loaded != expected || names.is_some_and(|list| list.len() != expected) {
                warnings.push(format!("Morph count or name mismatch on {i}/{j}"));
            }
            for k in 0..expected {
                let name = names.and_then(|list| list.get(k));
                rows.push(format!("morph {i}/{j}/{k} {name:?}"));
            }
        }
    }
    for animation in source.animations() {
        let i = animation.index();
        let clip = model
            .animations
            .get(i)
            .and_then(|a| clips.get(&a.clip))
            .ok_or_else(|| format!("Missing clip {i}"))?;
        let curves: usize = clip.curves().values().map(Vec::len).sum();
        let channels = animation.channels().count();
        rows.push(format!(
            "clip {i} {:?} seconds={} curves={curves} channels={channels}",
            animation.name(),
            clip.duration()
        ));
        if curves != channels {
            warnings.push(format!("Clip {i} curve and channel counts differ"));
        }
        for channel in animation.channels() {
            if channel.sampler().input().sparse().is_some() {
                warnings.push(format!(
                    "Unsupported sparse timestamps in clip {i} channel {}",
                    channel.index()
                ));
            }
        }
    }
    Ok(Some(report))
}
