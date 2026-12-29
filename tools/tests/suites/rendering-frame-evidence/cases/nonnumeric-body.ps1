$scene.visible_body_m = 'Some([0.0, "bad", 0.0])'
Expect-FrameRefusal 'nonnumeric body' 'Invalid camera vector component' { Read-LiveFrameScene $scene $image contact 'contact.png' }
