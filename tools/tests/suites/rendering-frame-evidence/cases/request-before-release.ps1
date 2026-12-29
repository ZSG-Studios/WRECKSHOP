$attempts[0].first.stdoutLines.request = 12
Expect-FrameRefusal 'premature request' 'Candidate preceded' { Assert-LiveHoldRelease $stall $end @($done) $attempts }
