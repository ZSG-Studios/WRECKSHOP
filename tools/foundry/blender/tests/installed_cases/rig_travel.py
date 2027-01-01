"""Verify sampled motion on the actual deformation joint."""

from math import isclose

from .fixtures import assert_close, expect_refusal


def rig_travel_clip(animations):
    matches = [clip for clip in animations if clip["name"] == "RigTravel"]
    assert len(matches) == 1, "expected exactly one RigTravel clip"
    return matches[0]


def check_sample_times(times):
    # The fixture authors frames 1 through 9 at 24 fps.
    assert len(times) == 9 and all(
        isclose(time, frame / 24, rel_tol=0, abs_tol=1e-6)
        for frame, time in enumerate(times, start=1)
    ), "RigTravel samples must match frames 1 through 9 at 24 Hz"


def check_travel(translations):
    assert len(translations) > 2
    assert_close(translations[0], (0, 0, 0))
    assert_close(translations[-1], (1, 0, 0))
    for _, y, z in translations:
        assert_close((y, z), (0, 0))
    assert all(a[0] < b[0] for a, b in zip(translations, translations[1:])), (
        "deformation joint travel must advance along X at every sample"
    )


def check(fixtures):
    glb, skin = fixtures.rig_glb, fixtures.rig_skin
    animations = glb.doc["animations"]
    clip = rig_travel_clip(animations)
    channel, = (channel for channel in clip["channels"] if channel["target"]["path"] == "translation")
    assert channel["target"]["node"] == skin["joints"][0]
    sampler = clip["samplers"][channel["sampler"]]
    assert sampler.get("interpolation", "LINEAR") == "LINEAR"
    times = [time for time, in glb.bounded_rows(sampler["input"], "SCALAR")]
    check_sample_times(times)
    translations = glb.keyframes(sampler, "VEC3")
    check_travel(translations)
    expect_refusal("expected exactly one RigTravel clip", rig_travel_clip, [*animations, clip])
    mistimed = times.copy()
    mistimed[4] = (times[4] + times[5]) / 2
    expect_refusal("RigTravel samples must match frames 1 through 9 at 24 Hz",
                   check_sample_times, mistimed)
    reversed_sample = [translations[0], (-0.25, 0, 0), *translations[2:]]
    expect_refusal("deformation joint travel must advance along X at every sample",
                   check_travel, reversed_sample)
