$logs = New-ReadbackLog -Duplicate
Expect-FrameRefusal 'repeated extraction' 'repeated extraction for contact.png' { Get-LiveVisualEvidence @logs }
