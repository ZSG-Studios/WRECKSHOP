param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-LiveProtocolDigest ('a' * 64) ('A' * 64)
