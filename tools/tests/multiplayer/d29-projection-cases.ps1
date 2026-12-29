#Requires -Version 7.2
$ErrorActionPreference='Stop'
$tools=(Resolve-Path "$PSScriptRoot/../..").Path
$scenarioRoot=Join-Path $tools 'live/scenarios'
. "$scenarioRoot/d29-plan.ps1"
. "$tools/live/session/d29-control-exercise.ps1"
. "$tools/live/session/full-plan.ps1"
. "$tools/live/session/full-display-review.ps1"

function Assert-D29Refusal([scriptblock]$Operation,[string]$Reason){
    $failure=try{$null=& $Operation;''}catch{$_.Exception.Message}
    if(!$failure.Contains($Reason)){throw "Expected $Reason ; observed $failure"}
}
function Pack-D29Plan($Plan){
    ,[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Plan -Depth 50 -Compress))
}

$workspace=Split-Path $tools -Parent
$scratchRoot=Join-Path $workspace ".data/testing/d29-projection-$([Guid]::NewGuid().ToString('N'))"
$stockBytes=[IO.File]::ReadAllBytes("$scenarioRoot/first-playable.psd1")
$mapBytes=[IO.File]::ReadAllBytes("$scenarioRoot/d29-map.psd1")
$oracleBytes=[IO.File]::ReadAllBytes("$PSScriptRoot/expected.psd1")
$pins=@{Commit=('a'*40);ProtocolSha256=('A'*64);HookSha256=('B'*64);
    ArtifactSha256=@{client=('C'*64);server=('D'*64);worker=('E'*64);module=('F'*64)}}
$roles=@{'A:1'='A';'B:1'='B';'B:2'='BClean'}
$anchor=4000
$originalControls='addon-disabled','movement-denied','position-hidden','contact-hidden','grants-restored',
    'expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control'
$originalFences='5120|5200|5280|5360|5440|5520|5600|5680|5760|5840'
foreach($case in 'FullDisplay','AddonDenial'){
    $scratch=(New-Item -ItemType Directory -Path (Join-Path $scratchRoot $case) -Force).FullName
    $actual=New-LiveD29ScenarioProjection -ReviewedCase $case -Pins $pins -ScratchDirectory $scratch -AnchorTick $anchor
    $original=$actual.OriginalPlan
    $refs=@{}
    foreach($key in $roles.Keys){$refs[$key]=$original.Scripts[$key]+@{Role=$roles[$key]}}
    $inputs=@{ScenarioBytes=$stockBytes;MapBytes=$mapBytes;ExpectedBytes=$oracleBytes;Pins=$pins;
        ScratchDirectory=$scratch;ScriptReferences=$refs;AnchorTick=$anchor}
    $independent=New-PK39D29Projection -Case $case @inputs
    $nativePlan=Pack-D29Plan $actual.Plan
    $sha=Get-PK39Sha256 $nativePlan
    Assert-PK39D29Annotation $independent $nativePlan $sha $case
    if(!$actual.ClaimsOnly -or !$actual.RequiresIndependentOriginalSelection -or $original.Steps.Count -ne 46 -or
       $original.ContainsKey('D29Exercise') -or $original.ContainsKey('FullDisplay') -or
       ($original.ProtectedControls -join '|') -cne ($originalControls -join '|')){
        throw 'Held scope or original stock plan changed'
    }
    $control=@($actual.Plan.Steps|Where-Object Action -CEQ 'Control')
    if($case -ceq 'FullDisplay'){
        if($actual.Plan.Steps.Count -ne 44 -or $control.Count -ne 8 -or
            $control[2].Control -cne 'grants-restored' -or $control[2].BeforeTick -ne 5280 -or
            $independent.Expected.Samples.Count -ne 25 -or @($independent.Expected.Samples|ForEach-Object To).Count -ne 44){
            throw 'Display proof order, cutoff or oracle changed'
        }
        $launcher=@{mode='Full';anchorTick=$anchor;materializedPlanSha256=$sha}
        $receipt=@{mode='Full';materializedPlanSha256=$sha}
        $review=@{PlanBytes=$nativePlan;PlanSha256=$sha;OriginalPlan=$original;ControlExercise=$case}
        if(!(Open-LiveFullDisplayReview $launcher $receipt $actual.Plan $review).SplitDisplay){throw 'EV88 display reader did not open'}
        $review.ControlExercise='AddonDenial'
        Assert-D29Refusal {Open-LiveFullDisplayReview $launcher $receipt $actual.Plan $review} 'control exercise'
    }elseif($actual.Plan.Steps.Count -ne 46 -or ($control.Control -join '|') -cne ($originalControls -join '|') -or
        ($control.BeforeTick -join '|') -cne $originalFences -or $actual.Plan.ContainsKey('FullDisplay')){
        throw 'Distinct denial scope or deadline changed'
    }
    "PASS d29-$case-exact-projection"
    $missing=$actual.Plan.Clone()
    $missing.Remove('D29Exercise')
    $missingBytes=Pack-D29Plan $missing
    Assert-D29Refusal {Assert-PK39D29Annotation $independent $missingBytes (Get-PK39Sha256 $missingBytes) $case} 'annotation selection differs'
    $other=if($case -ceq 'FullDisplay'){'AddonDenial'}else{'FullDisplay'}
    Assert-D29Refusal {Assert-PK39D29Annotation $independent $nativePlan $sha $other} 'projection selection differs'
    "PASS d29-$case-case-binding"
}
$wrong=$inputs.Clone()
$wrong.MapBytes=$stockBytes
Assert-D29Refusal {New-PK39D29Projection -Case FullDisplay @wrong} 'SH50 authored D29 map'
$wrong=$inputs.Clone()
$wrong.ScenarioBytes=$mapBytes
Assert-D29Refusal {New-PK39D29Projection -Case FullDisplay @wrong} 'stock first-playable scenario'
'PASS d29-stock-and-map-are-distinct'
