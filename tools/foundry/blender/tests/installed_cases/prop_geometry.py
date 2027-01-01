"""Correlate gate geometry, UVs and shape keys after hierarchy conversion."""

from foundry_glb import check_root, check_transform

from .fixtures import assert_close, expect_refusal


def check_vertices(positions, uvs, deltas):
    assert len(positions) == len(uvs) == len(deltas) == 3
    assert set(zip(positions, uvs, deltas)) == {
        ((0, 0, 0), (0, 1), (0, 0, 0)),
        ((1, 0, 0), (1, 1), (0, 0, 0)),
        ((0, 1, 0), (0, 0), (0.25, 0, 0)),
    }, "per-vertex UV or Flex delta differs"


def check_role_metadata(pivot, panel):
    pivot_extras = pivot.get("extras", {})
    panel_extras = panel.get("extras", {})
    assert isinstance(pivot_extras, dict) and "fixture_role" not in pivot_extras, (
        "gate pivot must not carry panel role metadata"
    )
    assert isinstance(panel_extras, dict) and panel_extras.get("fixture_role") == "moving-panel", (
        "gate panel must carry the authored moving-panel role"
    )


def check_pivot_payload(pivot):
    extensions = pivot.get("extensions", {})
    assert (
        not {"mesh", "skin", "camera"}.intersection(pivot)
        and isinstance(extensions, dict)
        and "KHR_lights_punctual" not in extensions
    ), "gate pivot must be transform-only"


def check(fixtures):
    glb = fixtures.prop_glb
    nodes = glb.doc["nodes"]
    indices = glb.nodes_named(("GatePivot", "GatePanel"))
    pivot = nodes[indices["GatePivot"]]
    panel = nodes[indices["GatePanel"]]
    check_root(glb.doc, indices["GatePivot"])
    assert pivot["children"] == [indices["GatePanel"]]
    check_transform(pivot, (0, 2, 0))
    check_pivot_payload(pivot)
    expect_refusal(
        "gate pivot must be transform-only", check_pivot_payload, dict(pivot, mesh=panel["mesh"]),
    )
    light_extensions = dict(pivot.get("extensions", {}), KHR_lights_punctual={"light": 0})
    expect_refusal(
        "gate pivot must be transform-only", check_pivot_payload, dict(pivot, extensions=light_extensions),
    )
    check_role_metadata(pivot, panel)
    copied_role = dict(pivot, extras=dict(pivot.get("extras", {}), fixture_role="moving-panel"))
    expect_refusal(
        "gate pivot must not carry panel role metadata", check_role_metadata, copied_role, panel,
    )
    expect_refusal(
        "gate panel must carry the authored moving-panel role", check_role_metadata, pivot, dict(panel, extras={}),
    )
    mesh = glb.doc["meshes"][panel["mesh"]]
    primitive = glb.primitive(panel)
    attributes = primitive["attributes"]
    assert mesh["extras"]["targetNames"] == ["Flex"]
    target, = primitive["targets"]
    positions = glb.rows(attributes["POSITION"], "VEC3")
    normals = glb.rows(attributes["NORMAL"], "VEC3")
    uvs = glb.rows(attributes["TEXCOORD_0"], "VEC2")
    deltas = glb.rows(target["POSITION"], "VEC3")
    check_vertices(positions, uvs, deltas)
    glb.check_panel_triangle(primitive, positions)
    assert len(normals) == len(positions), "missing per-vertex gate normals"
    for normal in normals:
        assert_close(normal, (0, 0, 1))
    reason = "per-vertex UV or Flex delta differs"
    expect_refusal(reason, check_vertices, positions, uvs[1:] + uvs[:1], deltas)
    expect_refusal(reason, check_vertices, positions, uvs, deltas[1:] + deltas[:1])
