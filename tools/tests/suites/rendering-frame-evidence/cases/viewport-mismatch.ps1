$bad = $scene.Clone()
$bad.viewport = 'Some([801, 600])'
Expect-FrameRefusal 'stale viewport' 'Camera extent' { Read-LiveFrameScene $bad $image contact 'contact.png' }
