"""Correlate gate geometry, UVs and shape keys after hierarchy conversion."""

from foundry_glb import check_root

from .fixtures import assert_close, expect_refusal


def check_vertices(positions, uvs, deltas):
    assert len(positions) == len(uvs) == len(deltas) == 3
    assert set(zip(positions, uvs, deltas)) == {
        ((0, 0, 0), (0, 1), (0, 0, 0)),
        ((1, 0, 0), (1, 1), (0, 0, 0)),
        ((0, 1, 0), (0, 0), (0.25, 0, 0)),
    }, "per-vertex UV or Flex delta differs"


def check(fixtures):
    glb = fixtures.prop_glb
    nodes = glb.doc["nodes"]
    indices = glb.nodes_named(("GatePivot", "GatePanel"))
    pivot = nodes[indices["GatePivot"]]
    panel = nodes[indices["GatePanel"]]
    check_root(glb.doc, indices["GatePivot"])
    assert pivot["children"] == [indices["GatePanel"]]
    assert_close(pivot["translation"], (0, 2, 0))
    assert panel["extras"]["fixture_role"] == "moving-panel"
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
