"""An interrupted write must leave the real GLB and scene unchanged."""

from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import bpy


def check(fixtures):
    _ = fixtures.exported_prop
    pivot, panel = fixtures.select_prop()
    extension, output = fixtures.extension, fixtures.prop_path
    before = output.read_bytes()
    scene = bpy.context.scene
    frame = (scene.frame_current, scene.frame_subframe)
    action = panel.animation_data.action
    slot = panel.animation_data.action_slot

    def fail(**kwargs):
        Path(kwargs["filepath"]).write_bytes(b"incomplete")
        scene.frame_set(8)
        panel.animation_data.action = None
        panel.select_set(False)
        bpy.context.view_layer.objects.active = pivot
        raise RuntimeError("fixture interrupted export")

    fail.poll = lambda: True
    substitute = SimpleNamespace(path=bpy.path, ops=SimpleNamespace(export_scene=SimpleNamespace(gltf=fail)))
    with patch.object(extension.export, "bpy", substitute):
        try:
            bpy.ops.export_scene.wreckshop_foundry(filepath=str(output))
        except RuntimeError as error:
            assert "fixture interrupted export" in str(error), error
        else:
            raise AssertionError("Interrupted export should fail")

    assert output.read_bytes() == before
    assert not list(output.parent.glob(".foundry-*"))
    assert (scene.frame_current, scene.frame_subframe) == frame
    assert panel.animation_data.action == action and panel.animation_data.action_slot == slot
    assert set(bpy.context.selected_objects) == {pivot, panel}
    assert bpy.context.view_layer.objects.active == panel
