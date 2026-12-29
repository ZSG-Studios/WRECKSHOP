$scene.camera_xyzw = 'Some([0, 0, 0, 0])'
Expect-FrameRefusal 'zero orientation' 'Zero camera quaternion' { Read-LiveFrameScene $scene $image contact 'contact.png' }
