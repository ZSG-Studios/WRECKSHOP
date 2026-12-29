param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-PinFailure 'Incomplete NUL-delimited' { Get-LivePinSourceRows $fixture ' M game/a.rs' }
