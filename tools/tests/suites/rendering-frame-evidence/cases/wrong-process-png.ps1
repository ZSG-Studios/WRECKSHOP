$image.path = '"other/contact.png"'
Expect-FrameRefusal 'wrong process PNG' 'process PNG' { Read-LiveFrameScene $scene $image contact 'contact.png' }
