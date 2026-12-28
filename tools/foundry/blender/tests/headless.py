"""Exercise the installed export operator and inspect its GLB independently."""

import json
import math
from pathlib import Path
import struct
import sys
from types import SimpleNamespace
from unittest.mock import patch

import addon_utils
import bpy


def mesh_object(name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(0, 0, 0), (1, 0, 0), (0, 0, 1)], [], [(0, 1, 2)])
    uv = mesh.uv_layers.new(name="AssetUV")
    for item, coordinate in zip(uv.uv, [(0, 0), (1, 0), (0, 1)]):
        item.vector = coordinate
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def object_node(name, data=None):
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    return obj


def read_glb(path):
    raw = path.read_bytes()
    assert struct.unpack_from("<4sII", raw) == (b"glTF", 2, len(raw))
    size, tag = struct.unpack_from("<I4s", raw, 12)
    assert tag == b"JSON"
    binary_size, binary_tag = struct.unpack_from("<I4s", raw, 20 + size)
    binary = raw[28 + size:]
    assert binary_tag == b"BIN\0" and len(binary) == binary_size
    return json.loads(raw[20:20 + size]), binary


def values(document, binary, index, width):
    accessor = document["accessors"][index]
    view = document["bufferViews"][accessor["bufferView"]]
    assert accessor["componentType"] == 5126
    offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    stride = view.get("byteStride", width * 4)
    return [
        struct.unpack_from(f"<{width}f", binary, offset + i * stride)
        for i in range(accessor["count"])
    ]


def keyed_clip(target, path, name, start, end, index=-1):
    owner = target.id_data
    action = bpy.data.actions.new(name)
    owner.animation_data_create().action = action
    target.keyframe_insert(data_path=path, index=index, frame=1)
    if index == -1:
        setattr(target, path, end)
    else:
        getattr(target, path)[index] = end
    target.keyframe_insert(data_path=path, index=index, frame=9)
    if index == -1:
        setattr(target, path, start)
    else:
        getattr(target, path)[index] = start
    return action


def make_fixture():
    pivot = object_node("GatePivot")
    pivot.location.z = 2
    panel = mesh_object("GatePanel")
    panel.parent = pivot
    panel["fixture_role"] = "moving-panel"
    panel.shape_key_add(name="Basis")
    shape = panel.shape_key_add(name="Flex")
    shape.data[2].co.x = 0.25
    keyed_clip(shape, "value", "FlexClip", 0.0, 1.0)
    keyed_clip(panel, "location", "OpenGate", 0.0, 1.5, index=0)

    material = bpy.data.materials.new("Enamel")
    nodes = material.node_tree.nodes
    pbr = nodes.get("Principled BSDF")
    image_texture = nodes.new("ShaderNodeTexImage")
    image_texture.image = bpy.data.images.new("Albedo", 2, 2)
    image_texture.image.generated_color = (0.7, 0.3, 0.1, 1.0)
    material.node_tree.links.new(image_texture.outputs["Color"], pbr.inputs["Base Color"])
    finish = nodes.new("ShaderNodeTexImage")
    finish.image = bpy.data.images.new("MetalRough", 2, 2)
    finish.image.colorspace_settings.name = "Non-Color"
    finish.image.generated_color = (1.0, 0.45, 0.1, 1.0)
    channels = nodes.new("ShaderNodeSeparateColor")
    material.node_tree.links.new(finish.outputs["Color"], channels.inputs["Color"])
    material.node_tree.links.new(channels.outputs["Green"], pbr.inputs["Roughness"])
    material.node_tree.links.new(channels.outputs["Blue"], pbr.inputs["Metallic"])
    panel.data.materials.append(material)

    check_material = bpy.data.materials.new("Check Material")
    panel.data.materials.append(check_material)
    check_nodes = check_material.node_tree.nodes
    noise = check_nodes.new("ShaderNodeTexNoise")
    noise.name = "Unbaked Roughness"
    check_shader = check_nodes.get("Principled BSDF")
    check_material.node_tree.links.new(noise.outputs["Fac"], check_shader.inputs["Roughness"])
    nodes.new("ShaderNodeTexVoronoi").name = "Unused Voronoi"
    mesh_object("Unselected prop")
    return pivot, panel


def make_rig():
    armature = bpy.data.armatures.new("TestRig")
    rig = object_node("GateRig", armature)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    control = armature.edit_bones.new("CTRL")
    control.tail.y = 1
    control.use_deform = False
    deform = armature.edit_bones.new("DEF")
    deform.tail.y = 1
    bpy.ops.object.mode_set(mode="OBJECT")
    constraint = rig.pose.bones["DEF"].constraints.new("COPY_LOCATION")
    constraint.target = rig
    constraint.subtarget = "CTRL"
    keyed_clip(rig.pose.bones["CTRL"], "location", "RigTravel", 0.0, 1.0, index=0)

    skin = mesh_object("SkinnedPanel")
    skin.parent = rig
    weight = skin.vertex_groups.new(name="DEF")
    weight.add([0, 1, 2], 1, "REPLACE")
    modifier = skin.modifiers.new("Rig skin", "ARMATURE")
    modifier.object = rig
    return rig, skin


def assert_close(actual, expected):
    assert len(actual) == len(expected) and all(
        math.isclose(a, b, abs_tol=1e-6) for a, b in zip(actual, expected)
    ), (actual, expected)


def check_glb(path):
    document, binary = read_glb(path)
    nodes = document["nodes"]
    indices = {node["name"]: index for index, node in enumerate(nodes)}
    assert set(indices) == {"GatePivot", "GatePanel"}
    pivot = nodes[indices["GatePivot"]]
    panel = nodes[indices["GatePanel"]]
    assert pivot["children"] == [indices["GatePanel"]]
    assert_close(pivot["translation"], (0, 2, 0))
    assert panel["extras"]["fixture_role"] == "moving-panel"
    mesh = document["meshes"][panel["mesh"]]
    primitive = mesh["primitives"][0]
    attributes = primitive["attributes"]
    assert set(values(document, binary, attributes["POSITION"], 3)) == {
        (0, 0, 0), (1, 0, 0), (0, 1, 0),
    }
    assert set(values(document, binary, attributes["TEXCOORD_0"], 2)) == {
        (0, 1), (1, 1), (0, 0),
    }
    assert mesh["extras"]["targetNames"] == ["Flex"]
    assert (0.25, 0.0, 0.0) in values(document, binary, primitive["targets"][0]["POSITION"], 3)
    pbr = document["materials"][primitive["material"]]["pbrMetallicRoughness"]
    for slot in ("baseColorTexture", "metallicRoughnessTexture"):
        texture = document["textures"][pbr[slot]["index"]]
        image = document["images"][texture["source"]]
        view = document["bufferViews"][image["bufferView"]]
        offset = view.get("byteOffset", 0)
        assert image["mimeType"] == "image/png" and binary[offset:offset + 8] == b"\x89PNG\r\n\x1a\n"
    assert pbr["baseColorTexture"]["index"] != pbr["metallicRoughnessTexture"]["index"]
    clips = {clip["name"]: clip for clip in document["animations"]}
    for name, channel_path, width, end in [
        ("OpenGate", "translation", 3, (1.5, 0.0, 0.0)),
        ("FlexClip", "weights", 1, (1.0,)),
    ]:
        clip = clips[name]
        channel = next(c for c in clip["channels"] if c["target"]["path"] == channel_path)
        assert channel["target"]["node"] == indices["GatePanel"]
        sampler = clip["samplers"][channel["sampler"]]
        samples = values(document, binary, sampler["output"], width)
        # Cubic glTF output places the value between its incoming and outgoing tangents.
        assert_close(samples[-2 if sampler["interpolation"] == "CUBICSPLINE" else -1], end)


def check_rig(path):
    document, binary = read_glb(path)
    nodes = document["nodes"]
    assert {"GateRig", "SkinnedPanel", "DEF"} <= {node["name"] for node in nodes}
    assert "CTRL" not in {node["name"] for node in nodes}
    skin, = document["skins"]
    assert [nodes[index]["name"] for index in skin["joints"]] == ["DEF"]
    bind, = values(document, binary, skin["inverseBindMatrices"], 16)
    assert_close(bind[12:15], (0, 0, 0))
    clip = next(clip for clip in document["animations"] if clip["name"] == "RigTravel")
    channel = next(c for c in clip["channels"] if c["target"]["path"] == "translation")
    assert nodes[channel["target"]["node"]]["name"] == "DEF"
    sampler = clip["samplers"][channel["sampler"]]
    translations = values(document, binary, sampler["output"], 3)
    assert len(translations) > 2
    assert_close(translations[0], (0, 0, 0))
    assert_close(translations[-1], (1, 0, 0))


def check_failure(extension, output, pivot, panel):
    before = output.read_bytes()
    scene = bpy.context.scene
    frame = (scene.frame_current, scene.frame_subframe)
    action = panel.animation_data.action
    slot = panel.animation_data.action_slot

    def fail(**kwargs):
        Path(kwargs["filepath"]).write_bytes(b"incomplete")
        scene.frame_set(8)
        panel.animation_data.action = None
        panel.select_set(False)
        bpy.context.view_layer.objects.active = pivot
        raise RuntimeError("fixture interrupted export")

    fail.poll = lambda: True
    substitute = SimpleNamespace(path=bpy.path, ops=SimpleNamespace(export_scene=SimpleNamespace(gltf=fail)))
    with patch.object(extension.export, "bpy", substitute):
        try:
            bpy.ops.export_scene.wreckshop_foundry(filepath=str(output))
        except RuntimeError as error:
            assert "fixture interrupted export" in str(error), error
        else:
            raise AssertionError("Interrupted export should fail")

    assert output.read_bytes() == before
    assert not list(output.parent.glob(".foundry-*"))
    assert (scene.frame_current, scene.frame_subframe) == frame
    assert panel.animation_data.action == action and panel.animation_data.action_slot == slot
    assert set(bpy.context.selected_objects) == {pivot, panel}
    assert bpy.context.view_layer.objects.active == panel


def main(directory):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    module = next(m.__name__ for m in addon_utils.modules() if m.__name__.endswith(".wreckshop_foundry"))
    extension = addon_utils.enable(module)
    assert extension is not None
    scene = bpy.context.scene
    pivot, panel = make_fixture()
    panel.select_set(True)
    output = directory / "foundry-props.glb"
    output.write_bytes(b"previous export")
    try:
        bpy.ops.export_scene.wreckshop_foundry(filepath=str(output))
    except RuntimeError as error:
        assert "GatePivot" in str(error), error
    else:
        raise AssertionError("Missing parent should reject export")
    assert output.read_bytes() == b"previous export"
    pivot.select_set(True)
    bpy.context.view_layer.objects.active = panel
    scene.frame_set(4, subframe=0.375)
    animation = panel.animation_data
    state_before = (
        animation.action, animation.action_slot, tuple(panel.location),
        panel.data.shape_keys.key_blocks["Flex"].value,
    )
    warnings = list(extension.export.material_warnings({panel}))
    assert len(warnings) == 1 and "Check Material" in warnings[0] and "Unbaked Roughness" in warnings[0]
    assert bpy.ops.export_scene.wreckshop_foundry(filepath=str(output)) == {"FINISHED"}
    assert (scene.frame_current, scene.frame_subframe) == (4, 0.375)
    assert set(bpy.context.selected_objects) == {pivot, panel}
    assert bpy.context.view_layer.objects.active == panel
    assert bpy.context.mode == "OBJECT"
    assert state_before == (
        animation.action, animation.action_slot, tuple(panel.location),
        panel.data.shape_keys.key_blocks["Flex"].value,
    )
    check_glb(output)
    check_failure(extension, output, pivot, panel)

    pivot.select_set(False)
    panel.select_set(False)
    rig, skin = make_rig()
    skin.select_set(True)
    rig_output = directory / "foundry-rig.glb"
    assert bpy.ops.export_scene.wreckshop_foundry(filepath=str(rig_output), rigify=True) == {"FINISHED"}
    check_rig(rig_output)
    addon_utils.disable(module)
    print("FOUNDRY HEADLESS PASS")


main(Path(sys.argv[sys.argv.index("--") + 1]))
