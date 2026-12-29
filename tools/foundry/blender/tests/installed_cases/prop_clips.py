"""Verify unambiguous object and shape key channels and sampled endpoints."""

from collections import Counter

from .fixtures import assert_close, expect_refusal


def expected_channel(clip, channel_path, panel_index):
    expected = {"path": channel_path, "node": panel_index}
    matching = [channel for channel in clip["channels"] if channel["target"] == expected]
    assert len(matching) == 1, "expected exactly one gate channel for the panel and path"
    return matching[0]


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
        expect_refusal(
            "expected exactly one gate channel for the panel and path",
            expected_channel, {"channels": [*clip["channels"], channel]},
            channel_path, fixtures.panel_index,
        )
