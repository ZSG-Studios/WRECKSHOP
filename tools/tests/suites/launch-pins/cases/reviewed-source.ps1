param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-LivePinSource @{Commit = $revision; SourceSha256 = $reviewed} $revision $reviewed
