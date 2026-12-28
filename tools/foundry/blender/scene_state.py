"""Restore editor state around the stock exporter's animation sampling."""

from contextlib import contextmanager

_TRANSFORM = (
    "location", "rotation_mode", "rotation_euler", "rotation_quaternion",
    "rotation_axis_angle", "scale",
)
_OBJECT_TRANSFORM = _TRANSFORM + (
    "delta_location", "delta_rotation_euler", "delta_rotation_quaternion", "delta_scale",
)


def _snapshot(target, attributes):
    values = {}
    for name in attributes:
        value = getattr(target, name)
        values[name] = tuple(value) if not isinstance(value, str) else value
    return target, values


def _restore(target, values):
    for name, value in values.items():
        current = getattr(target, name)
        if not isinstance(current, (str, int, float, bool)):
            current = tuple(current)
        if current != value:
            setattr(target, name, value)


class _AnimationState:
    def __init__(self, data):
        self.data = data
        self.action = data.action
        self.slot = data.action_slot
        self.use_nla = data.use_nla
        self.tweak_mode = data.use_tweak_mode
        self.tracks = [(track, track.mute, track.is_solo) for track in data.nla_tracks]

    def restore(self):
        data = self.data
        if data.use_tweak_mode and not self.tweak_mode:
            data.use_tweak_mode = False
        if not self.tweak_mode or not data.use_tweak_mode:
            if data.action != self.action:
                data.action = self.action
            if self.action and data.action_slot != self.slot:
                data.action_slot = self.slot
        for track, mute, solo in self.tracks:
            _restore(track, {"mute": mute, "is_solo": solo})
        _restore(data, {"use_nla": self.use_nla, "use_tweak_mode": self.tweak_mode})


@contextmanager
def preserve_scene(context, assets):
    scene = context.scene
    frame = scene.frame_current
    subframe = scene.frame_subframe
    layer = context.view_layer
    active = layer.objects.active
    selection = [(obj, obj.select_get()) for obj in layer.objects]
    transforms = [_snapshot(obj, _OBJECT_TRANSFORM) for obj in assets]
    for obj in assets:
        if obj.pose:
            transforms.extend(_snapshot(bone, _TRANSFORM) for bone in obj.pose.bones)

    shape_keys = {
        obj.data.shape_keys for obj in assets if obj.type == "MESH" and obj.data.shape_keys
    }
    weights = [(key, key.value) for keys in shape_keys for key in keys.key_blocks]
    animations = [
        _AnimationState(owner.animation_data)
        for owner in assets | shape_keys if owner.animation_data
    ]
    try:
        yield
    finally:
        for animation in animations:
            animation.restore()
        scene.frame_set(frame, subframe=subframe)
        for target, values in transforms:
            _restore(target, values)
        for key, value in weights:
            _restore(key, {"value": value})
        for obj, selected in selection:
            if obj.select_get() != selected:
                obj.select_set(selected)
        if layer.objects.active != active:
            layer.objects.active = active
        layer.update()
