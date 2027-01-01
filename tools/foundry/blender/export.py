"""Selection checks and the stock glTF export profile."""

from os import fstat
from pathlib import Path
from struct import unpack
from tempfile import TemporaryDirectory

import bpy

from .materials import material_warnings
from .scene_state import preserve_scene


class ExportError(Exception):
    """An export failure the author can act on."""


def _selected_assets(context):
    selected = {obj for obj in context.view_layer.objects if obj.select_get()}
    if not selected:
        raise ExportError("Select the asset objects to export")

    missing = set()
    for obj in selected:
        if obj.parent and obj.parent not in selected:
            missing.add(obj.parent.name)
        if obj.type == "MESH":
            for modifier in obj.modifiers:
                if modifier.type == "ARMATURE" and modifier.object and modifier.object not in selected:
                    missing.add(modifier.object.name)
    if missing:
        raise ExportError(f"Also select these parents or armatures: {', '.join(sorted(missing))}")
    return selected


def _instance_objects(selected):
    """Include collection instance sources when auditing and restoring state."""
    objects = set(selected)
    pending = list(selected)
    while pending:
        obj = pending.pop()
        if obj.instance_type == "COLLECTION" and obj.instance_collection:
            added = set(obj.instance_collection.all_objects) - objects
            objects.update(added)
            pending.extend(added)
    return objects


def _complete_glb(file):
    """Check the stock exporter's JSON and optional BIN chunk framing."""
    with file.open("rb") as stream:
        header = stream.read(20)
        if len(header) != 20:
            return False
        magic, version, length, json_size, chunk = unpack("<4sIII4s", header)
        if magic != b"glTF" or version != 2 or length != fstat(stream.fileno()).st_size:
            return False
        if chunk != b"JSON" or not 0 < json_size <= length - 20 or json_size % 4:
            return False

        remaining = length - 20 - json_size
        if remaining == 0:
            return True
        if remaining <= 8:
            return False
        stream.seek(json_size, 1)
        bin_header = stream.read(8)
        if len(bin_header) != 8:
            return False
        bin_size, chunk = unpack("<I4s", bin_header)
        return chunk == b"BIN\0" and bin_size == remaining - 8 and bin_size % 4 == 0


def export_selected(context, filepath, rigify, warn):
    if context.mode != "OBJECT":
        raise ExportError("Switch to Object Mode to export")
    if context.scene.unit_settings.scale_length != 1.0:
        raise ExportError("Foundry requires metre-authored assets with Scene Unit Scale set to 1")
    if not filepath:
        raise ExportError("Choose a destination GLB file")

    selected = _selected_assets(context)
    assets = _instance_objects(selected)
    exporter = bpy.ops.export_scene.gltf
    try:
        available = exporter.poll()
    except AttributeError:
        available = False
    if not available:
        raise ExportError("Blender's stock glTF 2.0 exporter is unavailable")

    destination = Path(bpy.path.abspath(filepath))
    if filepath.endswith(("/", "\\")) or not destination.name or destination.is_dir():
        raise ExportError("Choose a destination GLB file")
    destination = destination.with_suffix(".glb")
    if destination.is_dir():
        raise ExportError("Choose a destination GLB file")
    if not destination.parent.is_dir():
        raise ExportError(f"Create the export directory first: {destination.parent}")
    for warning in material_warnings(assets):
        warn(warning)

    # Publish only after the exporter finishes and scene state is restored.
    with TemporaryDirectory(prefix=".foundry-", dir=destination.parent) as directory:
        temporary = Path(directory) / destination.name
        with preserve_scene(context, assets):
            result = exporter(
                filepath=str(temporary),
                export_format="GLB",
                use_selection=True,
                use_active_scene=True,
                export_yup=True,
                export_texcoords=True,
                export_materials="EXPORT",
                export_image_format="AUTO",
                export_apply=False,
                export_hierarchy_flatten_objs=False,
                export_hierarchy_flatten_bones=False,
                export_armature_object_remove=False,
                export_extras=True,
                export_cameras=True,
                export_lights=True,
                export_animations=True,
                export_animation_mode="ACTIONS",
                export_anim_single_armature=False,
                export_force_sampling=rigify,
                export_frame_step=1,
                export_def_bones=rigify,
                export_optimize_disable_viewport=False,
                export_skins=True,
                export_morph=True,
                export_morph_animation=True,
                will_save_settings=False,
            )
        if "FINISHED" not in result or not temporary.is_file() or not _complete_glb(temporary):
            raise ExportError("Blender's glTF exporter did not produce a complete GLB")
        temporary.replace(destination)
    return destination
