param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'missing anchor' 'Full anchor' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.Remove('AnchorTick');Prepare $x $annotated}
