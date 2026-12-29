$bad = $scene.Clone()
$bad.visible_body_m = 'Some([1, 2])'
Expect-FrameRefusal 'short body' 'Unexpected camera vector length' { Read-LiveFrameScene $bad $image contact 'contact.png' }
