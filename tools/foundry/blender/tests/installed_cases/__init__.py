"""Installed-extension tests in the full run's native order."""

from . import (
    missing_parent,
    material_warning,
    scene_restoration,
    prop_geometry,
    prop_textures,
    prop_clips,
    interrupted_export,
    rig_skin,
    rig_travel,
)

CASES = {
    "installed-missing-parent": missing_parent,
    "installed-material-warning": material_warning,
    "installed-scene-restoration": scene_restoration,
    "installed-prop-geometry": prop_geometry,
    "installed-prop-textures": prop_textures,
    "installed-prop-clips": prop_clips,
    "installed-interrupted-export": interrupted_export,
    "installed-rig-skin": rig_skin,
    "installed-rig-travel": rig_travel,
}
