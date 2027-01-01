"""Read the generated, embedded fixture format without Blender or the exporter."""

from collections import Counter
from hashlib import file_digest, sha256
import json
import math
import struct


TOLERANCE = 1e-5


class FixtureError(ValueError):
    pass


def require(condition, label):
    if not condition:
        raise FixtureError(label)


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate GLB JSON field: {key!r}")
        result[key] = value
    return result


def reject_constant(value):
    raise FixtureError(f"invalid GLB JSON numeric constant: {value}")


def finite_float(value):
    number = float(value)
    require(math.isfinite(number), f"nonfinite GLB JSON number: {value}")
    return number


def read_receipt(path):
    """A repeated digest field would let the last value silently win."""
    return json.loads(path.read_text(encoding="ascii"), object_pairs_hook=unique_object)


def file_sha256(path):
    with path.open("rb") as stream:
        return file_digest(stream, "sha256").hexdigest()


def reference(records, index, label):
    # JSON booleans and negative integers are valid Python list subscripts.
    require(isinstance(records, list) and type(index) is int and 0 <= index < len(records),
            f"invalid {label} reference: {index!r}")
    return records[index]


def check_node_links(doc):
    """Check links that fixture cases read or compare directly in the JSON."""
    nodes = doc.get("nodes", [])
    for scene in doc.get("scenes", []):
        for index in scene.get("nodes", []):
            reference(nodes, index, "scene node")
    for node in nodes:
        for index in node.get("children", []):
            reference(nodes, index, "child node")
        if "mesh" in node:
            reference(doc.get("meshes"), node["mesh"], "mesh")
        if "skin" in node:
            reference(doc.get("skins"), node["skin"], "skin")
    for skin in doc.get("skins", []):
        for index in skin["joints"]:
            reference(nodes, index, "skin joint")
    for mesh in doc.get("meshes", []):
        for primitive in mesh["primitives"]:
            if "material" in primitive:
                reference(doc.get("materials"), primitive["material"], "material")
    for clip in doc.get("animations", []):
        for channel in clip["channels"]:
            reference(clip["samplers"], channel["sampler"], "animation sampler")
            if "node" in channel["target"]:
                reference(nodes, channel["target"]["node"], "animation target")


def near(actual, expected, label):
    require(len(actual) == len(expected) and all(
        type(value) in (int, float) and math.isclose(value, target, rel_tol=0, abs_tol=TOLERANCE)
        for value, target in zip(actual, expected)
    ), f"{label}: expected {expected}, got {actual}")


class Glb:
    def __init__(self, path, expected_sha256=None):
        data = path.read_bytes()
        if expected_sha256 is not None:
            require(sha256(data).hexdigest() == expected_sha256, "GLB differs from the generated fixture")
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
        try:
            self.doc = json.loads(
                data[20:json_end].decode("utf-8"),
                object_pairs_hook=unique_object,
                parse_constant=reject_constant,
                parse_float=finite_float,
            )
        except (UnicodeDecodeError, json.JSONDecodeError) as error:
            raise FixtureError("invalid GLB JSON document") from error
        require(isinstance(self.doc, dict), "expected a GLB JSON object")
        require(self.doc["asset"]["version"] == "2.0", "expected glTF 2.0 asset metadata")
        buffers = self.doc["buffers"]
        require(len(buffers) == 1 and "uri" not in buffers[0], "expected one embedded buffer")
        self.buffer_length = buffers[0]["byteLength"]
        require(type(self.buffer_length) is int and 0 <= bin_len - self.buffer_length <= 3,
                "embedded buffer length mismatch")
        check_node_links(self.doc)

    def view(self, index):
        view = reference(self.doc["bufferViews"], index, "buffer view")
        reference(self.doc["buffers"], view["buffer"], "embedded buffer")
        start, length = view.get("byteOffset", 0), view["byteLength"]
        require(type(start) is int and type(length) is int and start >= 0 and length > 0
                and start + length <= self.buffer_length, f"buffer view {index}: byte range out of bounds")
        return view

    def rows(self, accessor_index, shape, components=(5126,)):
        accessor = reference(self.doc["accessors"], accessor_index, "accessor")
        component = accessor["componentType"]
        require(accessor["type"] == shape and type(component) is int and component in components,
                f"accessor {accessor_index}: unexpected shape or component type")
        require("sparse" not in accessor and not accessor.get("normalized"),
                f"accessor {accessor_index}: expected dense, unnormalized fixture data")
        view = self.view(accessor["bufferView"])
        form = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}[component]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[shape]
        item = struct.Struct("<" + form * width)
        start = view.get("byteOffset", 0)
        offset = accessor.get("byteOffset", 0)
        stride = view.get("byteStride", item.size)
        count = accessor["count"]
        length = view["byteLength"]
        component_size = struct.calcsize(form)
        require(type(offset) is int and type(count) is int and type(stride) is int
                and offset >= 0 and count > 0 and stride >= item.size
                and offset % component_size == 0 and (start + offset) % component_size == 0
                and ("byteStride" not in view or 4 <= stride <= 252 and stride % 4 == 0)
                and offset + (count - 1) * stride + item.size <= length,
                f"accessor {accessor_index}: invalid byte range or alignment")
        return [item.unpack_from(self.binary, start + offset + index * stride)
                for index in range(count)]

    def bounded_rows(self, accessor_index, shape):
        rows = self.rows(accessor_index, shape)
        accessor = self.doc["accessors"][accessor_index]
        require(all(math.isfinite(value) for row in rows for value in row),
                f"accessor {accessor_index}: nonfinite sample")
        columns = list(zip(*rows))
        for field, extreme in (("min", min), ("max", max)):
            bounds = accessor.get(field)
            require(isinstance(bounds, list), f"accessor {accessor_index}: missing {field} bounds")
            near(bounds, [extreme(column) for column in columns], f"accessor {accessor_index} {field} bounds")
        return rows

    def primitive(self, node):
        primitives = reference(self.doc["meshes"], node["mesh"], "mesh")["primitives"]
        require(len(primitives) == 1, "expected one triangle primitive")
        mode = primitives[0].get("mode", 4)
        require(type(mode) is int and mode == 4, "expected triangle primitive mode")
        return primitives[0]

    def check_panel_triangle(self, primitive, positions):
        # The gate and its skinned counterpart share one face, facing +Z after Y-up export.
        indices = list(range(len(positions)))
        if "indices" in primitive:
            indices = [i for i, in self.rows(primitive["indices"], "SCALAR", (5121, 5123, 5125))]
        require(len(positions) == 3 and sorted(indices) == [0, 1, 2],
                "panel must use each of its three vertices exactly once")
        a, b, c = (positions[i] for i in indices)
        require((b[0] - a[0]) * (c[1] - a[1]) > (b[1] - a[1]) * (c[0] - a[0]),
                "panel triangle must face positive Z")

    def keyframes(self, sampler, shape):
        """Read one value per key for translations or the fixture's single morph target."""
        times = [t for t, in self.bounded_rows(sampler["input"], "SCALAR")]
        require(len(times) >= 2 and times[0] >= 0 and all(math.isfinite(t) for t in times)
                and all(a < b for a, b in zip(times, times[1:])),
                "animation times must be finite, nonnegative and strictly increasing")
        interpolation = sampler.get("interpolation", "LINEAR")
        require(interpolation in ("STEP", "LINEAR", "CUBICSPLINE"), "unknown animation interpolation")
        values = self.rows(sampler["output"], shape)
        cubic = interpolation == "CUBICSPLINE"
        require(len(values) == len(times) * (3 if cubic else 1)
                and all(math.isfinite(v) for row in values for v in row),
                "animation keys must have matching finite values and tangents")
        # Cubic glTF samples store the value between the incoming and outgoing tangents.
        return values[1::3] if cubic else values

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
    scene = reference(doc["scenes"], doc.get("scene", 0), "scene")
    require(scene["nodes"] == [index], "unexpected scene roots")
