param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'missing script' 'script membership' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.Scripts=[ordered]@{'A:1'=$refs['A:1'];'B:1'=$refs['B:1']};Prepare $x $annotated}
