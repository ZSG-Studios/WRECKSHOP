"""Reject an invalid scale without replacing the successful chock export."""


def check(export, destination):
    import bpy

    original = destination.read_bytes()
    units = bpy.context.scene.unit_settings
    units.scale_length = 0.01
    try:
        export(filepath=str(destination))
    except RuntimeError as error:
        if "Scene Unit Scale set to 1" not in str(error):
            raise RuntimeError(f"Unexpected Foundry rejection: {error}") from error
    else:
        raise RuntimeError("Foundry accepted a chock authored at scale 0.01")
    finally:
        units.scale_length = 1.0
    if destination.read_bytes() != original:
        raise RuntimeError("Rejected Foundry export changed the previous GLB")
    print("PASS invalid unit scale rejected and previous GLB preserved", flush=True)
