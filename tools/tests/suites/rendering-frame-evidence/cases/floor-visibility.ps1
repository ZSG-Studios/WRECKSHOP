$bad = $scene.Clone()
$bad.visible_floor = 'false'
Expect-FrameRefusal 'missing floor' 'floor was absent' { Read-LiveFrameScene $bad $image contact 'contact.png' }
