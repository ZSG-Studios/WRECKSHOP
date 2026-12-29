$ErrorActionPreference = 'Stop'
$tools = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
. "$tools/live/session/full-plan.ps1"
. "$tools/live/scenarios/full-display.ps1"
. "$PSScriptRoot/../rendering-display/settings.ps1"

function MustRefuse([string]$Name,[string]$Pattern,[scriptblock]$Case){
    try{& $Case|Out-Null}catch{if($_.Exception.Message -notmatch $Pattern){throw};"PASS: $Name";return}
    throw "Expected refusal: $Name"
}
function Confirm-ToySettings($f) { Confirm-LiveFullDisplaySettingsEvidence @f }
