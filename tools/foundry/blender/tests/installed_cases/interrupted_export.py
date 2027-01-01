"""An interrupted or incomplete write must leave the real GLB and scene unchanged."""

from pathlib import Path
from struct import pack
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

    def write_incomplete(payload=before[:20], **kwargs):
        Path(kwargs["filepath"]).write_bytes(payload)
        scene.frame_set(8)
        panel.animation_data.action = None
        panel.select_set(False)
        bpy.context.view_layer.objects.active = pivot

    def fail(**kwargs):
        write_incomplete(**kwargs)
        raise RuntimeError("fixture interrupted export")

    def finish_incomplete(**kwargs):
        write_incomplete(**kwargs)
        return {"FINISHED"}

    # Header and JSON chunk are complete; each payload breaks one BIN framing rule.
    # A short BIN header needs no payload: the length checks leave at least 9 bytes.
    def finish_bad_bin(size, kind, data):
        payload = (pack("<4sIII4s", b"glTF", 2, 32 + len(data), 4, b"JSON") + b"{}  "
                   + pack("<I4s", size, kind) + data)

        def finish(**kwargs):
            write_incomplete(payload=payload, **kwargs)
            return {"FINISHED"}

        return finish

    for exporter, message in (
        (fail, "fixture interrupted export"),
        (finish_incomplete, "did not produce a complete GLB"),
        # Overstated size, empty chunk, wrong type, unaligned size.
        (finish_bad_bin(8, b"BIN\0", bytes(4)), "did not produce a complete GLB"),
        (finish_bad_bin(0, b"BIN\0", b""), "did not produce a complete GLB"),
        (finish_bad_bin(4, b"BIN ", bytes(4)), "did not produce a complete GLB"),
        (finish_bad_bin(5, b"BIN\0", bytes(5)), "did not produce a complete GLB"),
    ):
        exporter.poll = lambda: True
        substitute = SimpleNamespace(
            path=bpy.path, ops=SimpleNamespace(export_scene=SimpleNamespace(gltf=exporter)),
        )
        with patch.object(extension.export, "bpy", substitute):
            try:
                bpy.ops.export_scene.wreckshop_foundry(filepath=str(output))
            except RuntimeError as error:
                assert message in str(error), error
            else:
                raise AssertionError("Incomplete export should fail")

        assert output.read_bytes() == before
        assert not list(output.parent.glob(".foundry-*"))
        assert (scene.frame_current, scene.frame_subframe) == frame
        assert panel.animation_data.action == action and panel.animation_data.action_slot == slot
        assert set(bpy.context.selected_objects) == {pivot, panel}
        assert bpy.context.view_layer.objects.active == panel
