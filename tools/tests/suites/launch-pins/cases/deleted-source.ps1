param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-PinFailure 'Missing, conflicted or unsupported' { Get-LivePinSourceRows $fixture " D game/a.rs$([char]0)" }
