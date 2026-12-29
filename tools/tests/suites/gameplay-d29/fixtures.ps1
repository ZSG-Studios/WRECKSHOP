$gameplayFixtures = [IO.Path]::GetFullPath("$PSScriptRoot/../../multiplayer")
$ErrorActionPreference='Stop'
$tools=(Resolve-Path "$gameplayFixtures/../..").Path
$scenarioRoot=Join-Path $tools 'live/scenarios'
. "$scenarioRoot/d29-plan.ps1"
. "$tools/live/session/d29-control-exercise.ps1"
. "$tools/live/session/full-plan.ps1"
. "$tools/live/trace.ps1"
. "$tools/live/session/viewer-display.ps1"
. "$tools/live/session/full-viewer-display.ps1"
. "$tools/live/session/full-display-binding.ps1"
. "$tools/live/session/full-display-review.ps1"

function Assert-D29Refusal([scriptblock]$Operation,[string]$Reason,[switch]$Exact){
    $failure=try{$null=& $Operation;''}catch{$_.Exception.Message}
    if ($Exact) {
        if ($failure -cne $Reason) { throw "Expected $Reason, observed $failure" }
        return
    }
    if(!$failure.Contains($Reason)){throw "Expected $Reason ; observed $failure"}
}
function Pack-D29Plan($Plan){
    ,[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Plan -Depth 50 -Compress))
}

$workspace=Split-Path $tools -Parent
$projectionOptions = @{}
if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process') -or
    $env:WRECKSHOP_FIXTURE_TASK -or $env:WRECKSHOP_FIXTURE_RUN) {
    . "$gameplayFixtures/fixture-slot.ps1"
    $scratchRoot = Get-FixtureScratch 'test-live-fixtures' 'd29-projection'
    $projectionOptions.IsolatedFixture = $true
} else {
    $scratchRoot=$Inputs.CaseDirectory
}
$stockBytes=[IO.File]::ReadAllBytes("$scenarioRoot/first-playable.psd1")
$mapBytes=[IO.File]::ReadAllBytes("$scenarioRoot/d29-map.psd1")
$oracleBytes=[IO.File]::ReadAllBytes("$gameplayFixtures/expected.psd1")
$pins=@{Commit=('a'*40);ProtocolSha256=('A'*64);HookSha256=('B'*64);
    ArtifactSha256=@{client=('C'*64);server=('D'*64);worker=('E'*64);module=('F'*64)}}
$roles=@{'A:1'='A';'B:1'='B';'B:2'='BClean'}
$anchor=4000
$originalControls='addon-disabled','movement-denied','position-hidden','contact-hidden','grants-restored',
    'expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control'
$originalFences='5120|5200|5280|5360|5440|5520|5600|5680|5760|5840'

function Initialize-D29Fixture {
    $scratch=(New-Item -ItemType Directory -Path (Join-Path $scratchRoot $case) -Force).FullName
    if ($projectionOptions.Count) {
        $mismatch = 'Scenario scratch differs from the selected fixture run or case.'
        $otherCase = if ($case -ceq 'FullDisplay') { 'AddonDenial' } else { 'FullDisplay' }
        Assert-D29Refusal { Get-ScenarioFixtureRoot $scratch $otherCase } $mismatch -Exact
        Assert-D29Refusal { Get-ScenarioFixtureRoot (Join-Path $workspace '.data/testing') $case } $mismatch -Exact
        Assert-D29Refusal { Get-ScenarioFixtureRoot $scratch 'Readiness' } $mismatch -Exact
    }
    $actual=New-LiveD29ScenarioProjection -ReviewedCase $case -Pins $pins -ScratchDirectory $scratch -AnchorTick $anchor @projectionOptions
    $original=$actual.OriginalPlan
    $refs=@{}
    foreach($key in $roles.Keys){$refs[$key]=$original.Scripts[$key]+@{Role=$roles[$key]}}
    $projectionArgs=@{ScenarioBytes=$stockBytes;MapBytes=$mapBytes;ExpectedBytes=$oracleBytes;Pins=$pins;
        ScratchDirectory=$scratch;ScriptReferences=$refs;AnchorTick=$anchor}
}

function Initialize-D29Projection {
    $independent=New-PK39D29Projection -Case $case @projectionArgs
    $nativePlan=Pack-D29Plan $actual.Plan
    $sha=Get-PK39Sha256 $nativePlan
}

function Assert-OriginalD29Plan {
    Assert-PK39D29Annotation $independent $nativePlan $sha $case
    if(!$actual.ClaimsOnly -or !$actual.RequiresIndependentOriginalSelection -or $original.Steps.Count -ne 46 -or
       $original.ContainsKey('D29Exercise') -or $original.ContainsKey('FullDisplay') -or
       ($original.ProtectedControls -join '|') -cne ($originalControls -join '|')){
        throw 'Held scope or original stock plan changed'
    }
}
