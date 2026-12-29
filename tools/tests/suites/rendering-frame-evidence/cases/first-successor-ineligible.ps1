$attempts[0].first.bevyFrame = 126
Expect-FrameRefusal 'immediate successor' 'Candidate preceded' { Assert-LiveHoldRelease $stall $end @($done) $attempts }
