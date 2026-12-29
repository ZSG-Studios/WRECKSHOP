"""Verify sampled motion on the actual deformation joint."""

from .fixtures import assert_close


def check(fixtures):
    glb, skin = fixtures.rig_glb, fixtures.rig_skin
    clip = next(clip for clip in glb.doc["animations"] if clip["name"] == "RigTravel")
    channel = next(c for c in clip["channels"] if c["target"]["path"] == "translation")
    assert channel["target"]["node"] == skin["joints"][0]
    sampler = clip["samplers"][channel["sampler"]]
    translations = glb.keyframes(sampler, "VEC3")
    assert len(translations) > 2
    assert_close(translations[0], (0, 0, 0))
    assert_close(translations[-1], (1, 0, 0))
