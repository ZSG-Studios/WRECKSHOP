"""Warn for connected procedural and unsupported mapping nodes."""


def check(fixtures):
    _, panel = fixtures.prop
    material_warnings = fixtures.extension.export.material_warnings
    warnings = list(material_warnings({panel}))
    assert len(warnings) == 1 and "Check Material" in warnings[0] and "Unbaked Roughness" in warnings[0]

    tree = panel.data.materials["Enamel"].node_tree
    texture = next(node for node in tree.nodes if node.type == "TEX_IMAGE" and node.image.name == "Albedo")
    mapping = tree.nodes.new("ShaderNodeMapping")
    mapping.name = "Gate UV Transform"
    try:
        tree.links.new(mapping.outputs["Vector"], texture.inputs["Vector"])
        mapping.vector_type = "NORMAL"
        assert any("Gate UV Transform" in warning and "NORMAL mapping" in warning
                   for warning in material_warnings({panel}))

        mapping.vector_type = "POINT"
        mapping.inputs["Rotation"].default_value[0] = 0.25
        assert any("Gate UV Transform" in warning and "rotates about X or Y" in warning
                   for warning in material_warnings({panel}))

        mapping.inputs["Rotation"].default_value = (0.0, 0.0, 0.25)
        assert list(material_warnings({panel})) == warnings
    finally:
        tree.nodes.remove(mapping)
