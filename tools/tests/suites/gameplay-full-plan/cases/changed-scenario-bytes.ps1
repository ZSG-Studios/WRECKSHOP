param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'changed scenario bytes' 'reviewed scenario bytes' {$sourceInputs.ScenarioBytes=$utf.GetBytes('@{}');try{Prepare $receipt $annotated}finally{$sourceInputs.ScenarioBytes=$scenarioBytes}}
