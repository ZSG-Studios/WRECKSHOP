//! One-shot inventory of a trusted Foundry stock asset in the Bevy client.
use bevy::{
    asset::{
        AssetPath, DependencyLoadState, LoadState, RecursiveDependencyLoadState, RenderAssetUsages,
    },
    gltf::{Gltf, GltfLoaderSettings, MAX_JOINTS, gltf::Semantic},
    prelude::{AnimationClip, AssetServer, Assets, Handle, Mesh},
};

pub struct Request {
    path: String,
    pending: Option<Handle<Gltf>>,
}

/// Use an immutable, export-specific path reserved for this probe.
pub fn request(server: &AssetServer, path: &str) -> Result<Request, String> {
    let asset = AssetPath::try_parse(path).map_err(|e| format!("{path}: {e:?}"))?;
    // Bevy dispatches by a case-sensitive extension even on Windows.
    if asset.label().is_some() || !asset.path().extension().is_some_and(|s| s == "glb") {
        return Err(format!("Expected a whole asset with lowercase .glb extension: {path}"));
    }
    if server.get_path_id(asset.clone()).is_some() {
        return Err(format!("Already tracked, use a fresh export path: {path}"));
    }
    let handle = server
        .load_builder()
        .with_settings(|s: &mut GltfLoaderSettings| {
            s.include_source = true;
            s.load_meshes = RenderAssetUsages::all();
            s.load_materials = RenderAssetUsages::all();
            s.load_animations = true;
        })
        .load(asset.into_owned());
    Ok(Request {
        path: path.to_owned(),
        pending: Some(handle),
    })
}

#[derive(Debug)]
pub struct Inventory {
    pub path: String,
    pub entries: Vec<String>,
    pub warnings: Vec<String>,
}

fn morph_target_count(
    source_vertices: usize,
    imported_vertices: usize,
    indexing_changed: bool,
    samples: usize,
) -> Result<usize, String> {
    // The loader stores target-major samples before it generates missing
    // normals. Vertex duplication can leave the sample layout unchanged.
    if source_vertices != imported_vertices {
        return Err(format!(
            "Morph vertex layout changed from {source_vertices} to {imported_vertices}"
        ));
    }
    if indexing_changed {
        return Err("Morph vertex indexing changed during import".into());
    }
    if imported_vertices == 0 || samples % imported_vertices != 0 {
        return Err(format!(
            "Incomplete morph data: {samples} samples for {imported_vertices} vertices"
        ));
    }
    Ok(samples / imported_vertices)
}

/// Poll in Update. Only a pending load retains its handle.
pub fn poll(
    server: &AssetServer,
    request: &mut Request,
    models: &Assets<Gltf>,
    meshes: &Assets<Mesh>,
    clips: &Assets<AnimationClip>,
) -> Result<Option<Inventory>, String> {
    use DependencyLoadState as Direct;
    use RecursiveDependencyLoadState as Recursive;
    let handle = request.pending.take().ok_or("Request already finished")?;
    match server.get_load_states(handle.id()) {
        Some((LoadState::Failed(e), _, _))
        | Some((_, Direct::Failed(e), _))
        | Some((_, _, Recursive::Failed(e))) => {
            return Err(format!("GLB load failed for {}: {e}", request.path));
        }
        Some((LoadState::Loaded, Direct::Loaded, Recursive::Loaded)) => {}
        None => return Err("Untracked stock asset".into()),
        _ => {
            request.pending = Some(handle);
            return Ok(None);
        }
    }
    let model = models.get(&handle).ok_or("Missing loaded GLB")?;
    let source = model
        .source
        .as_ref()
        .ok_or("Load with include_source first")?;
    for (kind, imported, declared) in [
        ("scene", model.scenes.len(), source.scenes().count()),
        ("node", model.nodes.len(), source.nodes().count()),
        ("material", model.materials.len(), source.materials().count()),
        ("skin", model.skins.len(), source.skins().count()),
        ("mesh", model.meshes.len(), source.meshes().count()),
        ("clip", model.animations.len(), source.animations().count()),
    ] {
        if imported != declared {
            return Err(format!("{kind} count mismatch: {imported} imported, {declared} declared"));
        }
    }
    let mut report = Inventory {
        path: request.path.clone(),
        entries: Vec::new(),
        warnings: Vec::new(),
    };
    let rows = &mut report.entries;
    let warnings = &mut report.warnings;
    for ext in source.extensions_used() {
        let required = source.extensions_required().any(|name| name == ext);
        warnings.push(format!(
            "Extension outside stock profile: {ext} required={required}"
        ));
    }
    if model.scenes.is_empty() {
        return Err("No scene to instantiate".into());
    }
    // Source indices preserve duplicate and absent names that a name map loses.
    for scene in source.scenes() {
        let roots: Vec<_> = scene.nodes().map(|node| node.index()).collect();
        rows.push(format!(
            "scene {} {:?} source_roots={roots:?}",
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
        if n.children.iter().copied().ne(node.children().map(|child| child.index()))
            || n.mesh != node.mesh().map(|mesh| mesh.index())
            || n.skin != node.skin().map(|skin| skin.index())
        {
            return Err(format!("Node {i} references differ from source"));
        }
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
        if s.joints.iter().copied().ne(skin.joints().map(|joint| joint.index())) {
            return Err(format!("Skin {i} joint order differs from source"));
        }
        if s.joints.len() > MAX_JOINTS {
            warnings.push(format!(
                "Skin {i} has {} joints, exceeding Bevy's {MAX_JOINTS} joint limit",
                s.joints.len()
            ));
        }
        rows.push(format!(
            "skin {i} {:?} imported={:?} joints={:?}",
            skin.name(), s.name, s.joints
        ));
    }
    for mesh in source.meshes() {
        let i = mesh.index();
        let m = model
            .meshes
            .get(i)
            .ok_or_else(|| format!("Missing mesh {i}"))?;
        if m.primitives.len() != mesh.primitives().count() {
            return Err(format!("Mesh {i} primitive count differs from source"));
        }
        rows.push(format!("mesh {i} {:?} imported={:?}", mesh.name(), m.name));
        for (j, primitive) in mesh.primitives().enumerate() {
            let p = m
                .primitives
                .get(j)
                .ok_or_else(|| format!("Missing primitive {i}/{j}"))?;
            if p.material != primitive.material().index() {
                return Err(format!("Material binding differs on {i}/{j}"));
            }
            let data = meshes
                .get(&p.mesh)
                .ok_or_else(|| format!("Missing mesh data {i}/{j}"))?;
            let expected = primitive.morph_targets().count();
            let names = data
                .try_morph_target_names()
                .map_err(|e| format!("{i}/{j}: {e:?}"))?;
            let access_error = |e| format!("Morph data {i}/{j}: {e:?}");
            let loaded = if data.try_has_morph_targets().map_err(access_error)? {
                let source_vertices = primitive
                    .get(&Semantic::Positions)
                    .ok_or_else(|| format!("Missing source POSITION on {i}/{j}"))?
                    .count();
                let vertices = data
                    .try_attribute(Mesh::ATTRIBUTE_POSITION)
                    .map_err(access_error)?
                    .len();
                let samples = data.try_morph_targets().map_err(access_error)?.len();
                let imported_indexed = data.try_indices_option().map_err(access_error)?.is_some();
                let indexing_changed = primitive.indices().is_some() != imported_indexed;
                morph_target_count(source_vertices, vertices, indexing_changed, samples)
                    .map_err(|error| format!("Primitive {i}/{j}: {error}"))?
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
            for k in 0..loaded {
                let name = names.and_then(|list| list.get(k));
                rows.push(format!("morph {i}/{j}/{k} {name:?}"));
            }
        }
    }
    for animation in source.animations() {
        let i = animation.index();
        let imported = model
            .animations
            .get(i)
            .ok_or_else(|| format!("Missing animation {i}"))?;
        let clip = clips
            .get(&imported.clip)
            .ok_or_else(|| format!("Missing clip {i}"))?;
        let curves: usize = clip.curves().values().map(Vec::len).sum();
        let channels = animation.channels().count();
        rows.push(format!(
            "clip {i} {:?} imported={:?} seconds={} curves={curves} channels={channels}",
            animation.name(),
            imported.name,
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

#[cfg(test)]
mod imported_morphs;

#[cfg(test)]
mod tests {
    use super::{imported_morphs::import, morph_target_count};

    include!("cases/counts_flattened_samples_by_vertex_stride.rs");
    include!("cases/rejects_vertex_expansion_even_when_samples_divide_evenly.rs");
    include!("cases/rejects_removed_indices_even_when_vertex_count_is_unchanged.rs");
    include!("cases/rejects_partial_sample_stride.rs");
    include!("cases/rejects_zero_vertex_stride.rs");
    include!("cases/imports_two_named_targets.rs");
    include!("cases/rejects_reordered_morph_vertices_after_normal_generation.rs");
}
