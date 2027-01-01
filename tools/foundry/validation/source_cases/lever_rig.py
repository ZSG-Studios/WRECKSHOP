"""Generate and check the two-joint lever, its motion and deformation."""

from collections import Counter
import math

from foundry_glb import check_root, check_transform, near, require

NAME = "lever-rig"
RIGIFY = True


def make(add_mesh):
    import bpy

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


def check_clip(glb, base, tip):
    animations = glb.doc["animations"]
    require(len(animations) == 1 and animations[0]["name"] == "Lever Lift", "expected Lever Lift clip")
    targets = set()
    for channel in animations[0]["channels"]:
        target = channel["target"]
        key = (target["node"], target["path"])
        require(key not in targets and key[0] in (base, tip)
                and key[1] in ("translation", "rotation", "scale"), "unexpected animation channel")
        targets.add(key)
        sampler = animations[0]["samplers"][channel["sampler"]]
        times = [value for (value,) in glb.bounded_rows(sampler["input"], "SCALAR")]
        shape = "VEC4" if key[1] == "rotation" else "VEC3"
        values = glb.rows(sampler["output"], shape)
        require(len(times) == len(values) and all(math.isfinite(time) and time >= 0 for time in times)
                and all(b > a for a, b in zip(times, times[1:])),
                "animation samples must have matching counts and finite, nonnegative increasing times")
        interpolation = sampler.get("interpolation", "LINEAR")
        require(interpolation in ("LINEAR", "STEP"), "unexpected sampled lever interpolation")
        if key == (tip, "translation"):
            require(interpolation == "LINEAR", "tip motion must interpolate")
            near([time - times[0] for time in times], [frame / 24 for frame in range(25)],
                 "one second of 24 Hz samples")
            peak = values[12]
            for sample in (values[0], values[-1]):
                near(sample, (0, 0.5, 0), "tip at rest")
            near(peak, (0, 0.9, 0), "tip at peak")
            for current in (values[:13], list(reversed(values[12:]))):
                require(all(b[1] > a[1] for a, b in zip(current, current[1:])), "tip must rise then fall")
            for sample in values:
                near((sample[0], sample[2]), (0, 0), "tip samples must stay on Y")
        else:
            expected = {"translation": (0, 0, 0), "rotation": (0, 0, 0, 1), "scale": (1, 1, 1)}
            for value in values:
                if key[1] == "rotation" and value[-1] < 0:
                    value = tuple(-component for component in value)
                near(value, expected[key[1]], "remaining joint channels stay at rest")
    require((tip, "translation") in targets, "missing sampled tip translation channel")
    return peak[1]


def check(glb):
    doc = glb.doc
    ids = glb.nodes_named(("Lever Rig", "Lever Base", "Lever Tip", "Lever Skin"))
    root, base, tip, mesh = (ids[name] for name in ("Lever Rig", "Lever Base", "Lever Tip", "Lever Skin"))
    nodes = doc["nodes"]
    check_root(doc, root)
    require(sorted(nodes[root]["children"]) == sorted((base, mesh)) and nodes[base]["children"] == [tip]
            and nodes[tip].get("children", []) == [] and nodes[mesh].get("children", []) == [],
            "lever skeleton hierarchy")
    for index in (root, base, mesh):
        check_transform(nodes[index])
    check_transform(nodes[tip], (0, 0.5, 0))
    skin = doc["skins"][nodes[mesh]["skin"]]
    joints = skin["joints"]
    require(sorted(joints) == sorted((base, tip)), "skin must reference the two deformation bones")
    matrices = glb.rows(skin["inverseBindMatrices"], "MAT4")
    require(len(matrices) == len(joints), "inverse bind matrix count")
    bind_y = {base: 0, tip: 0.5}
    for joint, matrix in zip(joints, matrices):
        near(matrix, (1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -bind_y[joint], 0, 1),
             "inverse bind matrix in column-major order")
    peak_y = {base: 0, tip: check_clip(glb, base, tip)}

    primitive = glb.primitive(nodes[mesh])
    attributes = primitive["attributes"]
    sets = {key for key in attributes if key.startswith(("JOINTS_", "WEIGHTS_"))}
    require(sets == {"JOINTS_0", "WEIGHTS_0"}, "expected exactly one set of lever skin influences")
    positions = glb.bounded_rows(attributes["POSITION"], "VEC3")
    normals = glb.rows(attributes["NORMAL"], "VEC3")
    influences = glb.rows(attributes["JOINTS_0"], "VEC4", (5121, 5123))
    weights = glb.rows(attributes["WEIGHTS_0"], "VEC4")
    require(len(positions) == len(normals) == len(influences) == len(weights) == 3,
            "expected three skinned vertices with normals")
    for normal in normals:
        near(normal, (0, 0, 1), "lever bind vertex normal")
    indices = glb.rows(primitive["indices"], "SCALAR", (5121, 5123, 5125))
    require(sorted(indices) == [(0,), (1,), (2,)], "skin geometry must use all three vertices")
    expected = {(0, 0, 0): (1, 0, 0), (0.25, 0.5, 0): (0.25, 0.75, 0.8),
                (0, 1, 0): (0, 1, 1.4)}
    actual = [tuple(round(value, 5) for value in point) for point in positions]
    require(set(actual) == expected.keys(), "lever bind mesh coordinates")
    a, b, c = (actual[index] for index, in indices)
    require((b[0] - a[0]) * (c[1] - a[1]) > (b[1] - a[1]) * (c[0] - a[0]),
            "lever triangle must face positive Z")
    for point, slots, amounts in zip(actual, influences, weights):
        require(all(slot < len(joints) for slot in slots) and all(amount >= 0 for amount in amounts),
                "invalid joint slot or negative weight")
        totals = Counter()
        for slot, amount in zip(slots, amounts):
            totals[joints[slot]] += amount
        base_weight, tip_weight, expected_peak = expected[point]
        near((totals[base], totals[tip]), (base_weight, tip_weight), f"joint weights at {point}")
        # The checked matrices and joint transforms differ only by translations along Y.
        bound = sum(amount * (point[1] + matrices[slot][13] + bind_y[joints[slot]])
                    for slot, amount in zip(slots, amounts))
        lifted = sum(amount * (point[1] + matrices[slot][13] + peak_y[joints[slot]])
                     for slot, amount in zip(slots, amounts))
        near((bound, lifted), (point[1], expected_peak), f"bind and animated vertex Y at {point}")
