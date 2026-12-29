param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-PinFailure 'Cannot find path' { Get-LivePinSourceRows $fixture "?? game/missing.rs$([char]0)" }
