param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$positive = Compare-LiveObservation (New-LiveTrace)
if ($positive.Result -cne 'pass' -or $positive.AuthoritySamples -ne 25 -or $positive.RecipientSamples -ne 44) {
    throw 'Positive trace did not pass with the expected sample counts'
}
'positive'
