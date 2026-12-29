param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
Assert-LiveTrialStageFields $root (New-StageDeclaration $impaired) $impaired
if ($impaired.Mode -cne 'GameplayImpaired' -or $impaired.FinalOffset -ne 57) { throw 'Wrong impaired selection.' }
