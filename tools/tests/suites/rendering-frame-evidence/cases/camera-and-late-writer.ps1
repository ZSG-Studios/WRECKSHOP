$view = Read-LiveFrameScene $scene $image contact 'contact.png'
if ($view.position[1] -ne 7 -or $view.orientation[3] -ne 1) { throw 'Wrong camera' }
Assert-LiveControlFrame $scene 108
if ((Assert-LiveHoldRelease $stall $end @($done) $attempts) -ne 13) { throw 'Wrong hold marker line' }
'PASS frame camera and late writer'
