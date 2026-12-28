"""Blender entry point for WRECKSHOP Foundry."""

import bpy
from bpy.props import BoolProperty, StringProperty
from bpy_extras.io_utils import ExportHelper

from .export import ExportError, export_selected


class FOUNDRY_OT_export_glb(bpy.types.Operator, ExportHelper):
    """Export the selected asset objects to a self-contained glTF binary"""

    bl_idname = "export_scene.wreckshop_foundry"
    bl_label = "Export WRECKSHOP GLB"
    filename_ext = ".glb"

    filter_glob: StringProperty(default="*.glb", options={"HIDDEN"})
    rigify: BoolProperty(
        name="Rigify Deformation Bones",
        description="Sample every frame and export deformation bones from the selected rig",
        default=False,
    )

    @classmethod
    def poll(cls, context):
        if context.mode != "OBJECT":
            cls.poll_message_set("Switch to Object Mode to export")
            return False
        return True

    def draw(self, _context):
        self.layout.prop(self, "rigify")

    def execute(self, context):
        try:
            destination = export_selected(
                context, self.filepath, self.rigify,
                lambda warning: self.report({"WARNING"}, warning),
            )
        except (ExportError, OSError, RuntimeError) as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        self.report({"INFO"}, f"Exported {destination.name}")
        return {"FINISHED"}


def _export_menu(menu, _context):
    menu.layout.operator(FOUNDRY_OT_export_glb.bl_idname, text="WRECKSHOP Foundry (.glb)")


def register():
    bpy.utils.register_class(FOUNDRY_OT_export_glb)
    bpy.types.TOPBAR_MT_file_export.append(_export_menu)


def unregister():
    bpy.types.TOPBAR_MT_file_export.remove(_export_menu)
    bpy.utils.unregister_class(FOUNDRY_OT_export_glb)
