# Preserve every numeric bit of the native parsed-load occurrence independently of public reader normalization.
function Convert-LiveContactOriginalLoadNumbers($Row) {
 if($Row -isnot [Collections.IDictionary]){throw 'Original parsed-load row unavailable.'}
 $copy=@{}+$Row
 foreach($n in 'sequence','elapsedNs','hostProcess'){
  $v=$Row[$n]
  if($v -is [System.Numerics.BigInteger]){
   if($v -lt [System.Numerics.BigInteger]::Zero -or $v -gt [System.Numerics.BigInteger][uint64]::MaxValue){throw 'Original parsed-load number outside range.'}
   $copy[$n]=[uint64]$v
  } elseif(!(Test-LivePublicGameIdentityNumber $v)){throw 'Original parsed-load number malformed.'}
 }
 $copy
}
function Get-LiveContactDenialOriginalScriptLoad($Binding,$OriginalA,$ClientPrefix,$Client,$ScriptObservationRef) {
    $s=$Binding.Scenario.Selection
    $capture=$ClientPrefix.CaptureRef
    if (!(Test-ContactDenialScalarText $ScriptObservationRef) -or !(Test-ContactDenialScalarText $capture) -or
        $capture -cne $OriginalA.ClientCaptureRef -or $ScriptObservationRef -ieq $capture -or
        $ScriptObservationRef -ieq $ClientPrefix.ConnectedRef) { throw 'Original A script observation reference differs.' }
    foreach ($header in $ClientPrefix.Header,$Client.Header) {
        if ($header -isnot [Collections.IDictionary] -or !(Test-ContactDenialScalarText $header.kind) -or
            $header.kind -cne 'capture' -or !(Test-ContactDenialScalarText $header.role) -or $header.role -cne 'client' -or
            !(Test-ContactDenialSlotInteger $header.schemaVersion) -or $header.schemaVersion -ne 1 -or
            !(Test-ContactDenialSlotInteger $header.runId) -or $header.runId -ne $s.Run -or
            !(Test-ContactDenialSlotInteger $header.sessionId) -or $header.sessionId -ne $s.Session -or
            !(Test-ContactDenialSlotInteger $header.process) -or $header.process -ne $OriginalA.Process) {
            throw 'Original A script capture identity differs.'
        }
    }
    $retained=@($ClientPrefix.Events | Where-Object { $_.Row.kind -ceq 'gameScriptLoaded' })
    $actual=@($Client.Rows | Where-Object kind -CEQ gameScriptLoaded)
    $connected=@($Client.Rows | Where-Object kind -CEQ gamePeerConnected)
    if ($retained.Count -ne 1 -or $actual.Count -ne 1 -or $connected.Count -ne 1) {
        throw 'Original A requires one observed loaded script and one Connected row.'
    }
    $witness=$retained[0]
    if (!(Test-ContactDenialScalarText $witness.SourceRef) -or $witness.SourceRef -cne $ScriptObservationRef -or
        !(Test-ContactDenialScalarText $witness.CaptureRef) -or $witness.CaptureRef -cne $capture) {
        throw 'Original retained loaded-script capture differs.'
    }
    $row=Convert-LiveContactOriginalLoadNumbers $actual[0]
    $expected=Convert-LiveContactOriginalLoadNumbers $witness.Row
    foreach ($field in 'sequence','elapsedNs','hostProcess') {
        if (!(Test-LivePublicGameIdentityNumber $row[$field]) -or !(Test-LivePublicGameIdentityNumber $expected[$field]) -or
            [uint64]$row[$field] -ne [uint64]$expected[$field]) { throw "Original loaded-script occurrence differs: $field." }
    }
    if ($row.sequence -eq 0 -or $row.sequence -ge $connected[0].sequence -or
        [uint64]$row.elapsedNs -gt [uint64]$connected[0].elapsedNs) {
        throw 'Original loaded script was not observed before Connected.'
    }
    if ([uint64]$row.hostProcess -ne [uint64]$s.HostProcess -or $row.sha256 -isnot [string] -or
        $row.sha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $expected.sha256 -isnot [string] -or
        $row.sha256 -cne $expected.sha256 -or $row.sha256 -cne $Binding.Scenario.Plan.ClientA.Sha256) {
        throw 'Original observed loaded script digest or Host differs.'
    }
    [ordered]@{ObservationRef=$ScriptObservationRef;CaptureRef=$capture;HostProcess=[uint64]$row.hostProcess
        Sequence=[uint64]$row.sequence;ElapsedNs=[uint64]$row.elapsedNs;Sha256=$row.sha256}
}

# Public original observations supplied by the existing owner. These functions
# do not acquire native identities or decide whether a role may start.
function Set-LiveContactDenialObservedHostPlan($Context, $HostPrefix, $AnchorTick) {
    $selection=$Context.ContactDenialStartupData.Selection
    if ($selection -isnot [Collections.IDictionary] -or $HostPrefix -isnot [Collections.IDictionary] -or
        !(Test-ContactDenialScalarText $HostPrefix.Path) -or !(Test-ContactDenialScalarText $HostPrefix.CaptureRef) -or
        $HostPrefix.LaneCommit -isnot [Collections.IDictionary] -or $AnchorTick -isnot [long]) {
        throw 'Original retained Host lane observation unavailable.'
    }
    $lane=$HostPrefix.LaneCommit
    foreach ($field in 'Run','Session','HostProcess','WorkerProcess','Tick','SourceSequence','SourceByteOffset','SourceByteLength') {
        if ($lane[$field] -isnot [long] -or $lane[$field] -le 0) {
            throw "Original retained Host lane coordinate unavailable: $field."
        }
    }
    if ($lane.Run -ne $selection.Run -or $lane.Session -ne $selection.Session -or
        $lane.HostProcess -ne $selection.HostProcess -or $lane.WorkerProcess -eq $lane.HostProcess) {
        throw 'Original retained Host lane belongs to a different invocation.'
    }
    $observed=@{
        AuthorityPath=$HostPrefix.Path; HostObservationRef=$HostPrefix.CaptureRef
        WorkerProcess=$lane.WorkerProcess; AnchorTick=$AnchorTick; ExactHostRow=$lane
    }
    Set-LiveContactDenialPublicHostPlan $Context $observed
}

function Set-LiveContactDenialObservedA($Context, $Binding, $Allocation, $ScriptObservationRef, $HostPrefix, $ClientPrefix) {
    $selection=$Binding.Scenario.Selection
    if ($selection -isnot [Collections.IDictionary] -or $Allocation -isnot [Collections.IDictionary] -or
        !(Test-ContactDenialScalarText $ScriptObservationRef) -or $ClientPrefix -isnot [Collections.IDictionary] -or
        !(Test-ContactDenialScalarText $Allocation.Participant) -or $Allocation.Participant -cne 'A:1' -or
        $Allocation.Attempt -isnot [int] -or $Allocation.Attempt -ne 1 -or
        !(Test-ContactDenialScalarText $Allocation.RunId) -or $Allocation.RunId -cne $selection.RunId) {
        throw 'Original A allocation and loaded script evidence unavailable.'
    }
    foreach ($field in 'Run','Session','HostProcess','Process') {
        $want=if($field -ceq 'Process'){$Allocation.Process}else{$selection[$field]}
        if ($Allocation[$field] -isnot [long] -or $Allocation[$field] -le 0 -or $Allocation[$field] -ne $want) {
            throw "Original A script belongs to a different invocation: $field."
        }
    }
    $original=@{
        RunId=$Allocation.RunId; Participant='A:1'; Attempt=1; Run=$Allocation.Run; Session=$Allocation.Session
        HostProcess=$Allocation.HostProcess; Process=$Allocation.Process; ClientCaptureRef=$ClientPrefix.CaptureRef
        SlotReviewRef=$selection.SlotReviewRef
    }
    $client=Read-ContactDenialOriginalRows $ClientPrefix.Path
    $load=Get-LiveContactDenialOriginalScriptLoad $Binding $original $ClientPrefix $client $ScriptObservationRef
    $original.ScriptSha256=$load.Sha256
    $early=Set-LiveContactDenialPublicOriginalA $Context $Binding $original $HostPrefix $ClientPrefix
    # Retain the independently observed parsed-load occurrence, not a requested digest.
    $Context.ContactDenialOriginalScriptLoad=$load
    $early
}
