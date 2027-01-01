"""Generate and check the chock, including surface orientation and enamel."""

from collections import Counter
import math
import struct
from types import SimpleNamespace

from foundry_glb import (
    TOLERANCE, FixtureError, Glb, check_root, check_transform, near, read_receipt, require,
)

NAME = "wheel-chock"
RIGIFY = False


def check_refused(read, label):
    try:
        read()
    except FixtureError as error:
        require(str(error) == label, f"expected refusal {label!r}, got {error}")
    else:
        raise FixtureError(f"accepted input that needs refusal: {label}")


def check_strict_readers():
    """Ambiguous or nonfinite JSON must be refused by the readers the checks use."""
    for body, label in (
        (b'{"asset":{},"asset":{}}', "duplicate GLB JSON field: 'asset'"),
        (b'{"asset":NaN}', "invalid GLB JSON numeric constant: NaN"),
        (b'{"asset":1e999}', "nonfinite GLB JSON number: 1e999"),
    ):
        document = body + b" " * (-len(body) % 4)
        data = (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(document), len(document), b"JSON")
                + document + struct.pack("<I4s", 0, b"BIN\0"))
        check_refused(lambda: Glb(SimpleNamespace(read_bytes=lambda: data)), label)
    receipt = SimpleNamespace(read_text=lambda encoding: '{"glb":"first","glb":"second"}')
    check_refused(lambda: read_receipt(receipt), "duplicate GLB JSON field: 'glb'")


def make(add_mesh):
    import bpy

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


def check_geometry(glb, primitive):
    attributes = primitive["attributes"]
    positions = glb.bounded_rows(attributes["POSITION"], "VEC3")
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


def check(glb):
    check_strict_readers()
    doc = glb.doc
    ids = glb.nodes_named(("Chock Mount", "Wheel Chock"))
    mount, chock = (doc["nodes"][ids[name]] for name in ("Chock Mount", "Wheel Chock"))
    check_root(doc, ids["Chock Mount"])
    require(mount.get("children") == [ids["Wheel Chock"]] and chock.get("children", []) == [],
            "chock must be a leaf under its parent pivot")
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
