$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/adapter.ps1"
$expectedInputs = @(
    '324 330 take','354 360 right','355 361 right','356 362 right','357 363 right',
    '374 380 left','375 381 left','376 382 left','394 400 right','395 401 right','396 402 right','397 403 right'
)
if ((@(Get-QA46TrialInput 300) -join '|') -cne ($expectedInputs -join '|')) { throw 'Scheduler mismatch' }
'PASS exact-12-targets-ordinary-lead'
function New-Witness {
    $poses = @{60=-90;61=-80;62=-70;63=-60;80=-70;81=-80;82=-90;100=-80;101=-70;102=-60;103=-50}
    $x = -100
    $authority = foreach ($offset in 59..110) {
        if ($poses.ContainsKey($offset)) { $x = $poses[$offset] }
        $edge = switch ($offset) { 63 {'begin'} 82 {'exit'} 102 {'begin'} default {'none'} }
        $hits = if ($offset -ge 102){2}elseif($offset -ge 63){1}else{0}
        @{Tick=[long](300+$offset);BodyId='fixture';Owner='A:1';Xmm=$x;Ymm=0;Zmm=0;Hits=$hits
          Inside=($offset -in 63..81 -or $offset -ge 102);Edge=$edge;EdgeRef="edge-$offset"}
    }
    $cues = foreach ($role in 'Host','A:1','B:1') {
        @{Role=$role;Id='new-cue';SourceRef="cue-$role";BodyId='fixture';BeginRef='edge-102';CommittedTick=403L}
    }
    @{
        AnchorTick=300L;BodyId='fixture';Authority=$authority;Cues=$cues
        Evidence=@{DeniedReadRef='denial-source';RestoredReadRef='restoration-source';CueCoverageRef='complete-streams';
                   DeniedBeginRef='edge-63';RestoredBeginRef='edge-102'}
    }
}
$positive = New-Witness
$result = Compare-QA46PhysicalTrial @positive
if ($result.ComparedAuthorityRows -ne 52 -or $result.RestoredCueId -cne 'new-cue') { throw 'Positive witness mismatch' }
'PASS complete-physical-and-fresh-cue'
$cases = @(
    @{Name='hold-repeat';Reason='Physical mismatch at +64';Edit={param($w) $w.Authority[5].Edge='begin'}}
    @{Name='exit-early';Reason='Physical mismatch at +81';Edit={param($w) $w.Authority[22].Edge='exit'}}
    @{Name='missing-final';Reason='Missing authority tick +110';Edit={param($w) $w.Authority=$w.Authority[0..50]}}
    @{Name='missing-denied-read';Reason='Missing external DeniedReadRef';Edit={param($w) $w.Evidence.Remove('DeniedReadRef')}}
    @{Name='old-begin-cue';Reason='Restored cue mismatch at Host';Edit={param($w) $w.Cues[0].BeginRef='edge-63'}}
    @{Name='missing-recipient';Reason='Expected one commit and two confirmed deliveries';Edit={param($w) $w.Cues=$w.Cues[0..1]}}
    @{Name='duplicate-source';Reason='Restored cue mismatch at B:1';Edit={param($w) $w.Cues[2].SourceRef=$w.Cues[1].SourceRef}}
)
foreach ($case in $cases) {
    $w = New-Witness
    & $case.Edit $w
    $errorMessage = $null
    try { $null = Compare-QA46PhysicalTrial @w } catch { $errorMessage = $_.Exception.Message }
    if ($errorMessage -cne $case.Reason) { throw "Unexpected verdict for $($case.Name): $errorMessage" }
    "PASS $($case.Name)"
}
