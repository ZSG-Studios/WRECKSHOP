"""Verify the actual rig attachment and all three vertices' skin influences."""

from .fixtures import assert_close, expect_refusal


def check_skin(glb, panel):
    assert panel.get("skin") == 0, "SkinnedPanel detached from its only skin"
    primitive = glb.primitive(panel)
    attributes = primitive["attributes"]
    sets = {key for key in attributes if key.startswith(("JOINTS_", "WEIGHTS_"))}
    assert sets == {"JOINTS_0", "WEIGHTS_0"}
    positions = glb.rows(attributes["POSITION"], "VEC3")
    joints = glb.rows(attributes["JOINTS_0"], "VEC4", (5121, 5123))
    weights = glb.rows(attributes["WEIGHTS_0"], "VEC4")
    assert len(positions) == len(joints) == len(weights) == 3
    assert set(positions) == {(0, 0, 0), (1, 0, 0), (0, 1, 0)}
    glb.check_panel_triangle(primitive, positions)
    for slots, amounts in zip(joints, weights):
        assert slots == (0, 0, 0, 0) and all(0 <= value <= 1 for value in amounts)
        assert_close((sum(amounts),), (1,))


def check(fixtures):
    glb, skin = fixtures.rig_glb, fixtures.rig_skin
    nodes = glb.doc["nodes"]
    assert {"GateRig", "SkinnedPanel", "DEF"} <= {node["name"] for node in nodes}
    assert "CTRL" not in {node["name"] for node in nodes}
    panel, = (node for node in nodes if node["name"] == "SkinnedPanel")
    check_skin(glb, panel)
    detached = dict(panel)
    del detached["skin"]
    expect_refusal("SkinnedPanel detached from its only skin", check_skin, glb, detached)
    bind, = glb.rows(skin["inverseBindMatrices"], "MAT4")
    # The rest joint is at the origin and its inverse bind rotates +90 degrees
    # about X to undo the exported joint basis, in glTF column-major order.
    assert_close(bind, (
        1, 0, 0, 0,
        0, 0, 1, 0,
        0, -1, 0, 0,
        0, 0, 0, 1,
    ))
