param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='hidden-contact-cue'; Error='contact-hidden/B:1 cue mismatch'; Change={
        param($t) (Get-BObservation $t contact-hidden).cueIds = @('third') } }
'hidden-contact-cue'
