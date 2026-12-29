param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-GraphFailure 'Missing or invalid protocol SHA-256' { Assert-LiveProtocolDigest ('a' * 64) '' }
