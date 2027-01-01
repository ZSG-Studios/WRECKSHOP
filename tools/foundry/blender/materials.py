"""Preflight material graphs for Blender features GLB cannot represent."""

_PBR_NODES = {
    "BSDF_PRINCIPLED", "TEX_IMAGE", "NORMAL_MAP", "SEPARATE_COLOR",
    "SEPRGB", "UVMAP", "TEX_COORD", "MAPPING", "REROUTE", "RGB", "VALUE",
}


def _linked_nodes(inputs):
    pending = [link for socket in inputs for link in socket.links if link.is_valid]
    visited = set()
    while pending:
        link = pending.pop()
        if link in visited:
            continue
        visited.add(link)
        yield link
        pending.extend(
            upstream for socket in link.from_node.inputs for upstream in socket.links
            if upstream.is_valid
        )


def _surface_shader(socket):
    while socket and socket.is_linked:
        node = socket.links[0].from_node
        if node.type != "REROUTE":
            return node
        socket = node.inputs[0]
    return None


def _material_issues(material):
    if not material.node_tree:
        return
    tree = material.node_tree
    output = tree.get_output_node("ALL")
    if output is None:
        yield "no active material output"
        return

    surface = _surface_shader(output.inputs.get("Surface"))
    if surface is None or surface.type != "BSDF_PRINCIPLED":
        yield "the surface is not driven by a Principled BSDF"
    for name in ("Volume", "Displacement"):
        socket = output.inputs.get(name)
        if socket and socket.is_linked:
            yield f"connected {name} on {output.name}"

    for link in _linked_nodes(output.inputs):
        node = link.from_node
        if node.type not in _PBR_NODES:
            yield f"unsupported or unverified node {node.name!r} ({node.bl_idname})"
        elif node.type == "TEX_IMAGE":
            if node.image is None:
                yield f"{node.name!r} has no image"
            elif node.image.source not in {"FILE", "GENERATED"}:
                yield f"{node.name!r} uses a {node.image.source} image source"
            if node.projection != "FLAT":
                yield f"{node.name!r} uses {node.projection} projection"
        elif node.type == "TEX_COORD" and link.from_socket.identifier != "UV":
            yield f"{node.name!r} uses {link.from_socket.name} coordinates"
        elif node.type == "NORMAL_MAP" and node.space != "TANGENT":
            yield f"{node.name!r} uses {node.space} normal space"
        elif node.type == "MAPPING":
            if node.vector_type not in {"POINT", "TEXTURE", "VECTOR"}:
                yield f"{node.name!r} uses {node.vector_type} mapping, which glTF export skips"
            elif any(node.inputs["Rotation"].default_value[:2]):
                yield f"{node.name!r} rotates about X or Y, which glTF export skips"


def material_warnings(objects):
    materials = {slot.material for obj in objects for slot in obj.material_slots if slot.material}
    for material in sorted(materials, key=lambda item: item.name_full):
        for issue in sorted(set(_material_issues(material))):
            yield f"Material {material.name_full!r}: {issue}. Check the GLB or bake to UV textures."
