$scene.ui_cue = 'false'
Expect-FrameRefusal 'contact HUD cue' 'HUD cue or world cue' { Read-LiveFrameScene $scene $image contact 'contact.png' }
