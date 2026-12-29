"""Preserve selection, animation, transforms and the subframe after a good export."""


def check(fixtures):
    pivot, panel = fixtures.prop
    before, after = fixtures.exported_prop
    assert before[:4] == ((4, 0.375), {pivot, panel}, panel, "OBJECT")
    assert after == before
    assert fixtures.prop_path.is_file() and fixtures.prop_path.stat().st_size > 0
