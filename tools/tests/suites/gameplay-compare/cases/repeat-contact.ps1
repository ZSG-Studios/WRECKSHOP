param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='repeat-contact'; Error='b-entry duplicate authority cue first'; Change={
        param($t) ($t.authority | Where-Object sample -CEQ 'b-entry').cueIds = @('first') } }
'repeat-contact'
