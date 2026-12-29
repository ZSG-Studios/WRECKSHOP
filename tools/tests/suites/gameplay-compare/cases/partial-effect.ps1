param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='partial-effect'; Error='bad-second-command rejected request changed the body revision'; Change={
        param($t) ($t.authority | Where-Object sample -CEQ 'bad-second-command').revision++ } }
'partial-effect'
