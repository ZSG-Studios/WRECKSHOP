param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../authority.ps1" -Leg 'zero'
[IO.File]::WriteAllText($path,(($capture[0..2] | ForEach-Object { $_ | ConvertTo-Json -Depth 5 -Compress }) -join [char]10)+[char]10)
Assert-ClosureRefusal 'prefix-without-footer' '*footer unavailable*' { Resolve-LiveTrialLauncherClosure $context $required }
