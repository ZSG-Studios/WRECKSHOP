param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../authority.ps1" -Leg 'zero'
[IO.File]::WriteAllText($path,$text.TrimEnd([char]10))
Assert-ClosureRefusal 'incomplete-final-line' '*incomplete row*' { Resolve-LiveTrialLauncherClosure $context $required }
