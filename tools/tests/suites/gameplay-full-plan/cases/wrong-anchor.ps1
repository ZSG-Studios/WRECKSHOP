param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'wrong anchor' 'Full anchor' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.AnchorTick=3001;Prepare $x $annotated}
