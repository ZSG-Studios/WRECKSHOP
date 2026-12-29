$bad = $scene.Clone()
$bad.cue_id = 'Some(5)'
Expect-FrameRefusal 'mixed cue' 'Readback and extraction disagree' { Read-LiveFrameScene $bad $image contact 'contact.png' }
