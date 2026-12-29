$request.kind = 'movement'
Expect-FrameRefusal 'wrong request kind' 'matching request before extraction' { Assert-LiveFrameRequest $request $scene $image }
