"""Generate the selected Foundry conformance source scenes in background Blender."""

import json
from pathlib import Path
import sys

import bpy

if bpy.app.version[:2] != (5, 3):
    raise RuntimeError(f"Foundry requires Blender 5.3, got {bpy.app.version_string}")

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import blender as foundry
from foundry_glb import file_sha256
from foundry_selection import operation, select
from source_cases import CASES, GLB_CASES


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = 24
    scene.render.fps_base = 1.0
    scene.frame_start = 1
    scene.frame_end = 25


def add_mesh(name, vertices, faces):
    mesh = bpy.data.meshes.new(name + " Geometry")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def generate(output, case):
    reset_scene()
    case.make(add_mesh)
    bpy.context.view_layer.update()
    for obj in bpy.context.view_layer.objects:
        obj.select_set(True)
    editable = output / (case.NAME + ".blend")
    saved = bpy.ops.wm.save_as_mainfile(filepath=str(editable))
    if saved != {"FINISHED"} or not editable.is_file() or not editable.stat().st_size:
        raise RuntimeError(f"Foundry could not save {editable}: {saved}")
    return output / (case.NAME + ".glb")


def main():
    output, cases = select(__doc__, CASES, sys.argv[sys.argv.index("--") + 1:])
    output.mkdir(parents=True, exist_ok=True)
    negative = cases.get("source-invalid-unit-scale")
    fixtures = {
        name: case for name, case in GLB_CASES.items()
        if name in cases or (negative and name == "source-wheel-chock")
    }
    for case in fixtures.values():
        for suffix in (".blend", ".glb", ".sha256.json"):
            path = output / (case.NAME + suffix)
            if path.exists():
                raise FileExistsError(f"Use a fresh run directory. Fixture already exists: {path}")

    for name, case in fixtures.items():
        registered = False
        try:
            with operation("GENERATED", name, case):
                destination = generate(output, case)
                foundry.register()
                registered = True
                export = bpy.ops.export_scene.wreckshop_foundry
                result = export(filepath=str(destination), rigify=case.RIGIFY)
                if result != {"FINISHED"} or not destination.is_file() or not destination.stat().st_size:
                    raise RuntimeError(f"Foundry export failed for {name}: {result}")
                with destination.with_suffix(".sha256.json").open("x", encoding="ascii") as receipt:
                    json.dump({"blend": file_sha256(destination.with_suffix(".blend")),
                               "glb": file_sha256(destination)}, receipt)
            if name == "source-wheel-chock" and negative:
                with operation("PASS", "source-invalid-unit-scale", negative):
                    negative.check(export, destination)
        finally:
            if registered:
                foundry.unregister()


if __name__ == "__main__":
    main()
