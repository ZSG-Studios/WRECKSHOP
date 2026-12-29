param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-PinFailure 'differ from the reviewed source capture' {
    Assert-LivePinSource @{Commit = $revision; SourceSha256 = ('B' * 64)} $revision $reviewed
}
