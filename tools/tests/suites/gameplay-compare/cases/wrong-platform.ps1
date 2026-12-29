param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='wrong-platform'; Error='Wrong trace schema or scope'; Change={
        param($t) $t.scope = 'linux-headless' } }
'wrong-platform'
