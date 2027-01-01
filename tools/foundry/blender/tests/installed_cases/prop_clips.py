"""Verify unambiguous object and shape key channels and sampled endpoints."""

from collections import Counter
import math

from .fixtures import assert_close, expect_refusal


def expected_channel(clip, channel_path, panel_index):
    expected = {"path": channel_path, "node": panel_index}
    matching = [channel for channel in clip["channels"] if channel["target"] == expected]
    assert len(matching) == 1, "expected exactly one gate channel for the panel and path"
    return matching[0]


def check_duration(first, last):
    # The authored gate action runs from frame 1 through frame 9 at 24 fps.
    assert math.isclose(last - first, 1 / 3, abs_tol=1e-6), "wrong gate clip duration"


def check(fixtures):
    glb = fixtures.prop_glb
    animations = glb.doc["animations"]
    assert Counter(clip.get("name") for clip in animations) == {"OpenGate": 1, "FlexClip": 1}
    clips = {clip["name"]: clip for clip in animations}
    for name, channel_path, shape, start, end in [
        ("OpenGate", "translation", "VEC3", (0.0, 0.0, 0.0), (1.5, 0.0, 0.0)),
        ("FlexClip", "weights", "SCALAR", (0.0,), (1.0,)),
    ]:
        clip = clips[name]
        channel = expected_channel(clip, channel_path, fixtures.panel_index)
        sampler = clip["samplers"][channel["sampler"]]
        samples = glb.keyframes(sampler, shape)
        assert_close(samples[0], start)
        assert_close(samples[-1], end)
        times = glb.rows(sampler["input"], "SCALAR")
        first, last = times[0][0], times[-1][0]
        check_duration(first, last)
        expect_refusal("wrong gate clip duration", check_duration, first, first + 2 * (last - first))
        expect_refusal(
            "expected exactly one gate channel for the panel and path",
            expected_channel, {"channels": [*clip["channels"], channel]},
            channel_path, fixtures.panel_index,
        )
