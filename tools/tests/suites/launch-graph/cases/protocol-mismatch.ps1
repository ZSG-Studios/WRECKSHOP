param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-GraphFailure 'protocol digests differ' { Assert-LiveProtocolDigest ('a' * 64) ('b' * 64) }
