$bad = $scene.Clone()
$bad.line = 31
Expect-FrameRefusal 'reordered readback' 'Readback and extraction disagree' { Read-LiveFrameScene $bad $image contact 'contact.png' }
