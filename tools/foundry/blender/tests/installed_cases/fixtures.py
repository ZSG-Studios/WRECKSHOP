"""Build each scene and obtain its actual operator output at most once per run."""

from functools import cached_property
import math

import bpy

from foundry_glb import file_sha256, Glb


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


def keyed_clip(target, path, name, start, end, index=-1):
    owner = target.id_data
    action = bpy.data.actions.new(name)
    owner.animation_data_create().action = action

    def assign(value):
        if index == -1:
            setattr(target, path, value)
        else:
            getattr(target, path)[index] = value

    # Set both values explicitly: a new shape key already holds 1.0.
    assign(start)
    target.keyframe_insert(data_path=path, index=index, frame=1)
    assign(end)
    target.keyframe_insert(data_path=path, index=index, frame=9)
    assign(start)
    return action


def make_fixture():
    scene = bpy.context.scene
    scene.render.fps = 24
    scene.render.fps_base = 1.0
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
    # Zero blue distinguishes the albedo from the blue metallic signal even after sRGB encoding.
    image_texture.image.generated_color = (0.7, 0.3, 0.0, 1.0)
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


def expect_refusal(reason, check, *args):
    try:
        check(*args)
    except AssertionError as error:
        assert str(error) == reason, error
    else:
        raise AssertionError(f"Missed negative control: {reason}")


def deselect():
    for obj in bpy.context.selected_objects:
        obj.select_set(False)


def scene_state(panel):
    scene = bpy.context.scene
    animation = panel.animation_data
    return (
        (scene.frame_current, scene.frame_subframe),
        set(bpy.context.selected_objects), bpy.context.view_layer.objects.active,
        bpy.context.mode, animation.action, animation.action_slot, tuple(panel.location),
        panel.data.shape_keys.key_blocks["Flex"].value,
    )


class Fixtures:
    def __init__(self, directory, extension):
        self.extension = extension
        self.prop_path = directory / "foundry-props.glb"
        self.rig_path = directory / "foundry-rig.glb"
        self.glb_digests = {}
        for path in (self.prop_path, self.rig_path):
            if path.exists():
                raise FileExistsError(f"Use a fresh run directory. Fixture already exists: {path}")

    @cached_property
    def prop(self):
        return make_fixture()

    def select_prop(self, parent=True):
        deselect()
        pivot, panel = self.prop
        pivot.select_set(parent)
        panel.select_set(True)
        bpy.context.view_layer.objects.active = panel
        bpy.context.scene.frame_set(4, subframe=0.375)
        return pivot, panel

    @cached_property
    def exported_prop(self):
        _, panel = self.select_prop()
        before = scene_state(panel)
        result = bpy.ops.export_scene.wreckshop_foundry(filepath=str(self.prop_path))
        assert result == {"FINISHED"}, result
        self.glb_digests[self.prop_path] = file_sha256(self.prop_path)
        return before, scene_state(panel)

    @cached_property
    def prop_glb(self):
        _ = self.exported_prop
        return Glb(self.prop_path, expected_sha256=self.glb_digests[self.prop_path])

    @cached_property
    def panel_index(self):
        return self.prop_glb.nodes_named(("GatePivot", "GatePanel"))["GatePanel"]

    @cached_property
    def rig_glb(self):
        deselect()
        _, skin = make_rig()
        skin.select_set(True)
        result = bpy.ops.export_scene.wreckshop_foundry(filepath=str(self.rig_path), rigify=True)
        assert result == {"FINISHED"}, result
        digest = file_sha256(self.rig_path)
        glb = Glb(self.rig_path, expected_sha256=digest)
        self.glb_digests[self.rig_path] = digest
        return glb

    @cached_property
    def rig_skin(self):
        document = self.rig_glb.doc
        skin, = document["skins"]
        assert [document["nodes"][index]["name"] for index in skin["joints"]] == ["DEF"]
        return skin
