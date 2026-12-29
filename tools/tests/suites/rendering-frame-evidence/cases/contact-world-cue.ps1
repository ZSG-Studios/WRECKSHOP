$scene.visible_sensor_cue = 'false'
Expect-FrameRefusal 'contact world cue' 'HUD cue or world cue' { Read-LiveFrameScene $scene $image contact 'contact.png' }
