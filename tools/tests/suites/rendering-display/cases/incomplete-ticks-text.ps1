param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplayClosureFixture
$f.Footer.incompleteTicks = '0'
Assert-DisplayRefusal { Confirm-LiveFullDisplaySessionClosure $f.Context } 'Invalid observation integer for Full display authority incompleteTicks'
'PASS: text incomplete tick count'
