$request.line = 11
Expect-FrameRefusal 'late request' 'matching request before extraction' { Assert-LiveFrameRequest $request $scene $image }
