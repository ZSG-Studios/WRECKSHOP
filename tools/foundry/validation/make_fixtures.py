"""Generate the Foundry conformance source scenes with background Blender."""

import argparse
import math
from pathlib import Path
import sys

import bpy


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = 24
    scene.render.fps_base = 1.0
    scene.frame_start = 1
    scene.frame_end = 25


def add_mesh(name, vertices, faces):
    mesh = bpy.data.meshes.new(name + " Geometry")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def make_prop():
    mount = bpy.data.objects.new("Chock Mount", None)
    bpy.context.collection.objects.link(mount)
    mount.location = (1, 2, 3)
    mount.rotation_euler.z = math.pi / 2

    prop = add_mesh(
        "Wheel Chock",
        [(0, 0, 0), (0.4, 0, 0), (0, 0, 0.2),
         (0, 0.3, 0), (0.4, 0.3, 0), (0, 0.3, 0.2)],
        [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)],
    )
    prop.parent = mount
    prop.location = (0.25, -0.5, 0.75)
    prop.scale = (2, 3, 4)

    material = bpy.data.materials.new("Yellow Enamel")
    surface = material.node_tree.nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = (0.72, 0.38, 0.06, 1)
    surface.inputs["Metallic"].default_value = 0.65
    surface.inputs["Roughness"].default_value = 0.42
    prop.data.materials.append(material)


def make_rig():
    data = bpy.data.armatures.new("Lever Armature")
    rig = bpy.data.objects.new("Lever Rig", data)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    base = data.edit_bones.new("Lever Base")
    base.head, base.tail = (0, 0, 0), (0, 0, 0.5)
    tip = data.edit_bones.new("Lever Tip")
    tip.head, tip.tail = (0, 0, 0.5), (0, 0, 1)
    tip.parent = base
    control = data.edit_bones.new("Lever Control")
    control.head, control.tail = (0.5, 0, 0.5), (0.5, 0, 1)
    control.parent = base
    control.use_deform = False
    bpy.ops.object.mode_set(mode="OBJECT")

    mesh = add_mesh("Lever Skin", [(0, 0, 0), (0.25, 0, 0.5), (0, 0, 1)], [(0, 1, 2)])
    mesh.parent = rig
    base_weights = mesh.vertex_groups.new(name="Lever Base")
    base_weights.add([0], 1.0, "REPLACE")
    base_weights.add([1], 0.25, "REPLACE")
    tip_weights = mesh.vertex_groups.new(name="Lever Tip")
    tip_weights.add([1], 0.75, "REPLACE")
    tip_weights.add([2], 1.0, "REPLACE")
    mesh.modifiers.new("Lever Deformation", "ARMATURE").object = rig

    constraint = rig.pose.bones["Lever Tip"].constraints.new("COPY_LOCATION")
    constraint.target = rig
    constraint.subtarget = "Lever Control"
    constraint.target_space = constraint.owner_space = "LOCAL"
    control_pose = rig.pose.bones["Lever Control"]
    for frame, height in ((1, 0.0), (13, 0.4), (25, 0.0)):
        control_pose.location.y = height
        control_pose.keyframe_insert(data_path="location", index=1, frame=frame)
    rig.animation_data.action.name = "Lever Lift"
    bpy.context.scene.frame_set(1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    for name in ("wheel-chock", "lever-rig"):
        for suffix in (".blend", ".glb"):
            if (output / (name + suffix)).exists():
                parser.error(f"Use a fresh run directory. Fixture already exists: {name + suffix}")

    sys.dont_write_bytecode = True
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    import blender as foundry

    for name, make_fixture in (("wheel-chock", make_prop), ("lever-rig", make_rig)):
        reset_scene()
        make_fixture()
        bpy.context.view_layer.update()
        for obj in bpy.context.view_layer.objects:
            obj.select_set(True)
        bpy.ops.wm.save_as_mainfile(filepath=str(output / (name + ".blend")))
        destination = output / (name + ".glb")
        foundry.register()
        try:
            export = bpy.ops.export_scene.wreckshop_foundry
            result = export(filepath=str(destination), rigify=make_fixture is make_rig)
            if result != {"FINISHED"}:
                raise RuntimeError(f"Foundry export failed for {name}: {result}")
            if make_fixture is make_prop:
                check_invalid_unit_scale(export, destination)
        finally:
            foundry.unregister()


def check_invalid_unit_scale(export, destination):
    original = destination.read_bytes()
    units = bpy.context.scene.unit_settings
    units.scale_length = 0.01
    try:
        export(filepath=str(destination))
    except RuntimeError as error:
        if "Scene Unit Scale set to 1" not in str(error):
            raise RuntimeError(f"Unexpected Foundry rejection: {error}") from error
    else:
        raise RuntimeError("Foundry accepted a chock authored at scale 0.01")
    finally:
        units.scale_length = 1.0
    if destination.read_bytes() != original:
        raise RuntimeError("Rejected Foundry export changed the previous GLB")
    print("PASS invalid unit scale rejected and previous GLB preserved", flush=True)


if __name__ == "__main__":
    main()
