$bad = $scene.Clone()
$bad.pf1_status = 'dropped'
Expect-FrameRefusal 'dropped PF1' 'matching queued PF1' { Assert-LiveControlFrame $bad 108 }
