"""Reject an incomplete selection and preserve any earlier output."""

import bpy


def check(fixtures):
    fixtures.select_prop(parent=False)
    output = fixtures.prop_path
    if not output.exists():
        output.write_bytes(b"previous export")
    previous = output.read_bytes()
    try:
        bpy.ops.export_scene.wreckshop_foundry(filepath=str(output))
    except RuntimeError as error:
        assert "GatePivot" in str(error), error
    else:
        raise AssertionError("Missing parent should reject export")
    assert output.read_bytes() == previous
