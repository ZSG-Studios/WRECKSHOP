param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$f=New-ToyFullSession
Submit-ToyFull $f
if($submitCalls -ne 1 -or $closedCalls -ne 0 -or $f.Context.FullDisplayRequest.expected.viewer_b -ne 72 -or
    $f.Context.FullDisplaySelection.HostProcess -ne 100){throw 'Submission waited for or altered original evidence'}
MustRefuse 'Full result is not read while Host active' 'original closed Host' {Confirm-LiveFullDisplaySessionClosure $f.Context}
if($closedCalls){throw 'Closed reader was invoked before the original Host drained'}
