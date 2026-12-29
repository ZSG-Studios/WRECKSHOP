"""Cases using the checkout's operator, with a separate standard-library GLB pass."""

from . import invalid_unit_scale, lever_rig, wheel_chock

GLB_CASES = {
    "source-wheel-chock": wheel_chock,
    "source-lever-rig": lever_rig,
}
CASES = {**GLB_CASES, "source-invalid-unit-scale": invalid_unit_scale}
