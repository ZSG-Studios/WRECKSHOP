param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplayClosureFixture
$f.Footer.workerTelemetryDrops = @(0)
Assert-DisplayRefusal { Confirm-LiveFullDisplaySessionClosure $f.Context } 'Invalid observation integer for Full display authority workerTelemetryDrops'
'PASS: array worker drop count'
