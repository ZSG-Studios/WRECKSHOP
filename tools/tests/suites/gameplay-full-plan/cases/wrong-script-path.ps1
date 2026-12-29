param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'wrong script path' 'script reference' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.Scripts['A:1'].Path="$path\scenario-inputs\B.txt";Prepare $x $annotated}
