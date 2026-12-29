param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'wrong reviewed annotation digest' 'reviewed annotation bytes' {Prepare $receipt $annotated ('9'*64)}
