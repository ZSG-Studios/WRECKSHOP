"""Warn once for the connected procedural material and ignore unused nodes."""


def check(fixtures):
    _, panel = fixtures.prop
    warnings = list(fixtures.extension.export.material_warnings({panel}))
    assert len(warnings) == 1 and "Check Material" in warnings[0] and "Unbaked Roughness" in warnings[0]
