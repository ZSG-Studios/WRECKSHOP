"""Check the two Foundry fixtures directly from their GLB JSON and binary data."""

import argparse
from collections import Counter
import json
import math
from pathlib import Path
import struct
import sys


TOLERANCE = 1e-5


class FixtureError(ValueError):
    pass


def require(condition, label):
    if not condition:
        raise FixtureError(label)


def near(actual, expected, label):
    require(len(actual) == len(expected) and all(
        math.isclose(value, target, rel_tol=0, abs_tol=TOLERANCE)
        for value, target in zip(actual, expected)
    ), f"{label}: expected {expected}, got {actual}")


class Glb:
    def __init__(self, path):
        data = path.read_bytes()
        require(len(data) >= 28, "GLB header and chunks are incomplete")
        require(struct.unpack_from("<4sII", data) == (b"glTF", 2, len(data)),
                "expected a GLB 2.0 header with matching length")
        json_len, json_type = struct.unpack_from("<I4s", data, 12)
        json_end = 20 + json_len
        require(json_type == b"JSON" and json_len % 4 == 0 and json_end + 8 <= len(data),
                "invalid GLB JSON chunk")
        bin_len, bin_type = struct.unpack_from("<I4s", data, json_end)
        self.binary = data[json_end + 8:]
        require(bin_type == b"BIN\x00" and bin_len % 4 == 0 and len(self.binary) == bin_len,
                "invalid GLB binary chunk")
        self.doc = json.loads(data[20:json_end])
        require(self.doc["asset"]["version"] == "2.0", "expected glTF 2.0 asset metadata")
        buffers = self.doc["buffers"]
        require(len(buffers) == 1 and "uri" not in buffers[0], "expected one embedded buffer")
        self.buffer_length = buffers[0]["byteLength"]
        require(0 <= bin_len - self.buffer_length <= 3, "embedded buffer length mismatch")

    def rows(self, accessor_index, shape, components=(5126,)):
        accessor = self.doc["accessors"][accessor_index]
        component = accessor["componentType"]
        require(accessor["type"] == shape and component in components,
                f"accessor {accessor_index}: unexpected shape or component type")
        require("sparse" not in accessor and not accessor.get("normalized"),
                f"accessor {accessor_index}: expected dense, unnormalized fixture data")
        view = self.doc["bufferViews"][accessor["bufferView"]]
        require(view["buffer"] == 0, "accessor must use the embedded buffer")
        form = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}[component]
        width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[shape]
        item = struct.Struct("<" + form * width)
        start = view.get("byteOffset", 0)
        offset = accessor.get("byteOffset", 0)
        stride = view.get("byteStride", item.size)
        count = accessor["count"]
        length = view["byteLength"]
        require(start >= 0 and start + length <= self.buffer_length and offset >= 0
                and count > 0 and stride >= item.size
                and offset + (count - 1) * stride + item.size <= length,
                f"accessor {accessor_index}: byte range out of bounds")
        return [item.unpack_from(self.binary, start + offset + index * stride)
                for index in range(count)]

    def primitive(self, node):
        primitives = self.doc["meshes"][node["mesh"]]["primitives"]
        require(len(primitives) == 1 and primitives[0].get("mode", 4) == 4,
                "expected one triangle primitive")
        return primitives[0]

    def nodes_named(self, names):
        nodes = self.doc["nodes"]
        require(Counter(node.get("name") for node in nodes) == Counter(names),
                "exported node names differ from the fixture")
        return {node["name"]: index for index, node in enumerate(nodes)}


def check_transform(node, translation=(0, 0, 0), rotation=(0, 0, 0, 1), scale=(1, 1, 1)):
    name = node["name"]
    require("matrix" not in node, f"{name}: expected decomposed TRS")
    near(node.get("translation", (0, 0, 0)), translation, f"{name} translation")
    actual = node.get("rotation", (0, 0, 0, 1))
    if actual[-1] < 0:
        actual = tuple(-value for value in actual)
    near(actual, rotation, f"{name} rotation")
    near(node.get("scale", (1, 1, 1)), scale, f"{name} scale")


def check_root(doc, index):
    require(doc["scenes"][doc.get("scene", 0)]["nodes"] == [index], "unexpected scene roots")


def check_geometry(glb, primitive):
    attributes = primitive["attributes"]
    positions = glb.rows(attributes["POSITION"], "VEC3")
    normals = glb.rows(attributes["NORMAL"], "VEC3")
    indices = [index for (index,) in glb.rows(primitive["indices"], "SCALAR", (5121, 5123, 5125))]
    require(len(indices) == 24 and len(normals) == len(positions)
            and all(index < len(positions) for index in indices), "expected eight indexed triangles")

    # Mesh-local positions after the Z-up to Y-up conversion.
    corners = [(0, 0, 0), (0.4, 0, 0), (0, 0.2, 0),
               (0, 0, -0.3), (0.4, 0, -0.3), (0, 0.2, -0.3)]
    rounded = [tuple(round(value, 5) for value in point) for point in positions]
    require(set(rounded) == set(corners), "chock mesh-local corner coordinates")
    point_ids = [corners.index(point) for point in rounded]
    expected_faces = {
        frozenset((0, 1, 2)): (1, (0, 0, 1)),
        frozenset((3, 4, 5)): (1, (0, 0, -1)),
        frozenset((0, 1, 3, 4)): (2, (0, -1, 0)),
        frozenset((1, 2, 4, 5)): (2, (1 / math.sqrt(5), 2 / math.sqrt(5), 0)),
        frozenset((0, 2, 3, 5)): (2, (-1, 0, 0)),
    }
    seen = set()
    face_counts = Counter()
    for offset in range(0, len(indices), 3):
        triangle = indices[offset:offset + 3]
        face = frozenset(point_ids[index] for index in triangle)
        require(len(face) == 3 and face not in seen, "degenerate or duplicate chock triangle")
        seen.add(face)
        matching = [side for side in expected_faces if face <= side]
        require(len(matching) == 1, "chock triangle does not belong to one expected face")
        side = matching[0]
        face_counts[side] += 1
        normal = expected_faces[side][1]
        a, b, c = (positions[index] for index in triangle)
        ux, uy, uz = (b[i] - a[i] for i in range(3))
        vx, vy, vz = (c[i] - a[i] for i in range(3))
        cross = (uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx)
        require(sum(x * y for x, y in zip(cross, normal)) > TOLERANCE, "chock triangle winding")
        for index in triangle:
            near(normals[index], normal, "chock vertex normal")
    require(face_counts == {face: count for face, (count, _) in expected_faces.items()},
            "incorrect chock triangle count per face")
    for side, count in face_counts.items():
        if count == 2:
            first, second = (triangle for triangle in seen if triangle <= side)
            diagonal = tuple(first & second)
            require(math.dist(*(corners[index] for index in diagonal)) == max(
                math.dist(corners[a], corners[b]) for a in side for b in side
            ), "chock quad triangles must share a diagonal")


def check_prop(glb):
    doc = glb.doc
    ids = glb.nodes_named(("Chock Mount", "Wheel Chock"))
    mount, chock = (doc["nodes"][ids[name]] for name in ("Chock Mount", "Wheel Chock"))
    check_root(doc, ids["Chock Mount"])
    require(mount.get("children") == [ids["Wheel Chock"]], "chock must retain its parent pivot")
    half_angle = math.sqrt(0.5)
    check_transform(mount, (1, 3, -2), (0, half_angle, 0, half_angle))
    check_transform(chock, (0.25, 0.75, 0.5), scale=(2, 4, 3))
    primitive = glb.primitive(chock)
    check_geometry(glb, primitive)
    material = doc["materials"][primitive["material"]]
    require(material["name"] == "Yellow Enamel", "chock material name and assignment")
    pbr = material["pbrMetallicRoughness"]
    near(pbr["baseColorFactor"], (0.72, 0.38, 0.06, 1), "enamel base color")
    near((pbr["metallicFactor"], pbr["roughnessFactor"]), (0.65, 0.42), "enamel metal and roughness")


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
        times = [value for (value,) in glb.rows(sampler["input"], "SCALAR")]
        shape = "VEC4" if key[1] == "rotation" else "VEC3"
        values = glb.rows(sampler["output"], shape)
        require(len(times) == len(values) and all(b > a for a, b in zip(times, times[1:])),
                "animation samples must have matching counts and increasing times")
        if key == (tip, "translation"):
            require(sampler.get("interpolation", "LINEAR") == "LINEAR", "tip motion must interpolate")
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


def check_rig(glb):
    doc = glb.doc
    ids = glb.nodes_named(("Lever Rig", "Lever Base", "Lever Tip", "Lever Skin"))
    root, base, tip, mesh = (ids[name] for name in ("Lever Rig", "Lever Base", "Lever Tip", "Lever Skin"))
    nodes = doc["nodes"]
    check_root(doc, root)
    require(sorted(nodes[root]["children"]) == sorted((base, mesh)) and nodes[base]["children"] == [tip],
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
    positions = glb.rows(attributes["POSITION"], "VEC3")
    influences = glb.rows(attributes["JOINTS_0"], "VEC4", (5121, 5123))
    weights = glb.rows(attributes["WEIGHTS_0"], "VEC4")
    require(len(positions) == len(influences) == len(weights) == 3, "expected three skinned vertices")
    indices = glb.rows(primitive["indices"], "SCALAR", (5121, 5123, 5125))
    require(sorted(indices) == [(0,), (1,), (2,)], "skin geometry must use all three vertices")
    expected = {(0, 0, 0): (1, 0, 0), (0.25, 0.5, 0): (0.25, 0.75, 0.8),
                (0, 1, 0): (0, 1, 1.4)}
    actual = [tuple(round(value, 5) for value in point) for point in positions]
    require(set(actual) == expected.keys(), "lever bind mesh coordinates")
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    for name, check in (("wheel-chock.glb", check_prop), ("lever-rig.glb", check_rig)):
        try:
            check(Glb(args.directory / name))
        except (OSError, ValueError, KeyError, IndexError, TypeError, struct.error) as error:
            sys.exit(f"FAIL {name}: {error}")
        print(f"PASS {name}", flush=True)


if __name__ == "__main__":
    main()
