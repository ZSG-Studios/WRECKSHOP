param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'wrong planner preimage' 'source preimage' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.PlannerSha256='9'*64;Prepare $x $annotated}
