# Original supervised developer fixture metadata only. No role launch or IO.
function New-LiveContactDenialScopeToken {
    for($i=0;$i -lt 4;$i++) {
        $bytes=[Security.Cryptography.RandomNumberGenerator]::GetBytes(8)
        $token=[BitConverter]::ToUInt64($bytes,0)
        if($token -ne 0){return $token}
    }
    throw 'ContactDenial local correlation token unavailable'
}
function New-LiveContactDenialStartupData($Context,$Explicit) {
 if(!$Explicit){return $null}
 if($Context.FullDisplayStartupData -or $Context.ContactDenialStartupData -or $Context.children.Count -ne 0){throw 'Conflicting or late original developer selection'}
 $selection=$Explicit.Selection
 if($selection -isnot [Collections.IDictionary] -or $Context.mode -cne 'ContactDenial' -or
    $selection.Mode -cne 'ContactDenial' -or $selection.Addon -cne 'movement-rust' -or
    $selection.RunId -cne $Context.runId -or $selection.RunId -notmatch '\A[A-Za-z0-9_-]{1,128}\z' -or
    $selection.Run -isnot [long] -or $selection.Session -isnot [long] -or
    $selection.Run -le 0 -or $selection.Session -le 0 -or $selection.Run -ne $Context.identity -or $selection.Session -ne $Context.identity -or
    $selection.VectorSha256 -cne '2C32DB2D3B2A470E2C0C2B80F50B1FE94730DC5F424DB4ECC7E69ADF902A6C10'){throw 'Original ContactDenial selection differs'}
 foreach($name in 'StartupRef','OwnerReleaseRef','SlotReviewRef','QpcDomainRef'){
    if($selection[$name] -isnot [string] -or [string]::IsNullOrWhiteSpace($selection[$name])){throw 'Original case review binding unavailable'}
 }
 foreach($name in 'PlayerA','PlayerB','HostProcess'){
    if($selection[$name] -isnot [long] -or $selection[$name] -le 0){throw 'Original game role binding differs'}
 }
 if($selection.PlayerA -eq $selection.PlayerB){throw 'Original distinct game roles required'}
 [long]$assignedHostCapture=$Context.processSeed + $Context.children.Count + 1
 if($assignedHostCapture -le 0 -or $selection.HostProcess -ne $assignedHostCapture){throw 'Original Host allocation differs'}
 # A supplied WindowsInstance is not adopted as the new local lifetime token.
 if($selection.Contains('WindowsInstance') -and $selection.WindowsInstance){throw 'Original scope token is owned by this setup'}
 [uint64]$scope=New-LiveContactDenialScopeToken
 if(!$scope){throw 'Original scope correlation unavailable'}
 $snapshot=@{}+$selection;$snapshot.WindowsInstance=$scope
 [ordered]@{Kind='SupervisedContactDenial';Selection=$snapshot;Scenario=$null;
    ScriptSha256=$null;ScriptBytes=$null;ScopeToken=$scope;
    Associations=[Collections.Generic.List[object]]::new();Closure=$null;Lifetime=$null;SharedScope=$null}
}
function Set-LiveContactDenialOriginalScenario($Context,$Scenario) {
 $data=$Context.ContactDenialStartupData
 if(!$data -or $data.Scenario -or @($data.Associations|Where-Object Role -CEQ 'A').Count){throw 'Original authored plan is absent or already bound'}
 $selection=$data.Selection
 $hosts=@($Context.children|Where-Object {$_.record.role -ceq 'Host' -and $_.record.attempt -eq 1})
 $hostBindings=@($data.Associations|Where-Object Role -CEQ 'Host')
 if($hosts.Count -ne 1 -or $hosts[0].record.identity -ne $selection.HostProcess -or
    $hostBindings.Count -ne 1 -or $hostBindings[0].Capture -ne $selection.HostProcess){throw 'Original Host has not reached source allocation'}
 if($Scenario -isnot [Collections.IDictionary] -or $Scenario.Selection -isnot [Collections.IDictionary]){throw 'Original authored scenario unavailable'}
 foreach($name in 'Mode','Addon','RunId','Run','Session','HostProcess','PlayerA','PlayerB','VectorSha256','StartupRef','OwnerReleaseRef','SlotReviewRef','QpcDomainRef','WindowsInstance'){
    if($Scenario.Selection[$name] -cne $selection[$name]){throw 'Original authored scenario scope differs'}
 }
 if($Scenario.ClientA.Participant -cne 'A:1' -or $Scenario.ClientA.Slot -isnot [long] -or $Scenario.ClientA.Slot -ne 1 -or
    $Scenario.ClientA.Player -ne $selection.PlayerA -or $Scenario.ClientA.Role -cne 'A' -or $Scenario.ClientA.Attempt -ne 1){throw 'Original authored role metadata differs'}
 $plan=$Scenario.Plan
 if($Scenario.Anchor.RunId -cne $selection.RunId -or $plan.RunId -cne $selection.RunId -or
    $plan.HostObservationRef -isnot [string] -or [string]::IsNullOrWhiteSpace($plan.HostObservationRef) -or
    $plan.ObservedTick -isnot [long] -or $plan.ObservedTick -le 0 -or $plan.AnchorTick -isnot [long] -or
    $plan.AnchorTick - $plan.ObservedTick -lt 300){throw 'Original retained anchor unavailable or too late'}
 $script=$Scenario.Plan.ClientA
 if($script.Bytes -isnot [byte[]] -or !$script.Bytes.Length -or $script.Bytes.Length -gt 16384 -or
    $script.Participant -cne 'A:1' -or $script.FileName -cne 'contact-denial-A.txt'){throw 'Original authored A script unavailable'}
 $sha=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($script.Bytes))
 if($script.Sha256 -cne $sha){throw 'Original authored A script digest differs'}
 $data.Scenario=[ordered]@{Selection=@{}+$selection;Anchor=@{}+$Scenario.Anchor;ClientA=@{}+$Scenario.ClientA;
    Plan=[ordered]@{RunId=$plan.RunId;HostObservationRef=$plan.HostObservationRef;ObservedTick=$plan.ObservedTick;AnchorTick=$plan.AnchorTick;TickRateHz=$plan.TickRateHz;InputLeadTicks=$plan.InputLeadTicks;FirstOfferTick=$plan.FirstOfferTick;FinalTick=$plan.FinalTick;ClientA=[ordered]@{Sha256=$sha;Bytes=[byte[]]$script.Bytes.Clone();Participant='A:1';FileName='contact-denial-A.txt'}}}
 $data.ScriptSha256=$sha;$data.ScriptBytes=[byte[]]$script.Bytes.Clone()
}
# Same original fixture owner's between-phase data callback, never a waiting loop.
function Set-LiveContactDenialOriginalAnchor($Context,$Anchor) {
 $data=$Context.ContactDenialStartupData
 if(!$data -or $data.Scenario -or $Anchor -isnot [Collections.IDictionary] -or
    $Anchor.Run -isnot [long] -or $Anchor.Session -isnot [long] -or $Anchor.HostProcess -isnot [long] -or
    $Anchor.RunId -cne $data.Selection.RunId -or $Anchor.Run -ne $data.Selection.Run -or
    $Anchor.Session -ne $data.Selection.Session -or $Anchor.HostProcess -ne $data.Selection.HostProcess){throw 'Original same-Host anchor unavailable'}
 $hosts=@($Context.children|Where-Object {$_.record.role -ceq 'Host' -and $_.record.attempt -eq 1})
 if($hosts.Count -ne 1 -or $hosts[0].record.identity -ne $data.Selection.HostProcess){throw 'Original Host allocation unavailable'}
 # Existing TB63 planner performs original vector/script/300-tick lead checks.
 $scenario=New-LiveContactDenialScenario $data.Selection $Anchor
 Set-LiveContactDenialOriginalScenario $Context $scenario
}

function Set-LiveContactDenialChildSelection {
 param([System.Collections.Generic.IDictionary[string,string]]$Environment,[Collections.IDictionary]$Context,[string]$Role,[int]$Attempt,[long]$AssignedCaptureIdentity)
 $field='WRECKSHOP_CONTACT_DENIAL_SELECTION'
 [void]$Environment.Remove($field)
 if(!$Context.Contains('ContactDenialStartupData') -or !$Context.ContactDenialStartupData){return}
 $data=$Context.ContactDenialStartupData;$s=$data.Selection
 if($Context.FullDisplayStartupData -or $Environment.ContainsKey('WRECKSHOP_ORDINARY_FULL_SELECTION')){throw 'Conflicting original child selections'}
 if($Role -cnotin @('Host','A','B')){return}
 if($Attempt -ne 1 -or $data.Kind -cne 'SupervisedContactDenial' -or $s.Mode -cne 'ContactDenial' -or
    $s.RunId -cne $Context.runId -or $s.Run -ne $Context.identity -or $s.Session -ne $Context.identity -or
    $data.ScopeToken -isnot [uint64] -or !$data.ScopeToken -or $AssignedCaptureIdentity -le 0 -or
    $Environment['WRECKSHOP_LIVE_RUN_ID'] -cne [string]$s.Run -or
    $Environment['WRECKSHOP_LIVE_SESSION_ID'] -cne [string]$s.Session -or
    $Environment['WRECKSHOP_LIVE_PROCESS_ID'] -cne [string]$AssignedCaptureIdentity){throw 'Original child capture binding differs'}
 if(@($data.Associations|Where-Object Role -CEQ $Role).Count){throw 'Original role already allocated'}

 [uint32]$hostPid=0
 if($Role -ceq 'Host'){
    if($AssignedCaptureIdentity -ne $s.HostProcess -or $Context.children.Count -ne 0){throw 'Actual original Host differs'}
 } else {
    $hosts=@($Context.children|Where-Object {$_.record.role -ceq 'Host' -and $_.record.attempt -eq 1})
    if($hosts.Count -ne 1 -or $hosts[0].record.identity -ne $s.HostProcess -or
       $hosts[0].record.pid -isnot [int] -or $hosts[0].record.pid -le 0 -or $AssignedCaptureIdentity -eq $s.HostProcess){throw 'Original retained Host unavailable'}
    $hostPid=[uint32]$hosts[0].record.pid
    if(!$data.Scenario){throw 'Original anchor callback has not supplied the authored plan'}
    if($Role -ceq 'B'){
       # Calls only the existing original assignment comparator; never readiness/motion.
       $original=$Context.ContactDenialOriginalA
       $as=@($Context.children|Where-Object {$_.record.role -ceq 'A' -and $_.record.attempt -eq 1})
       if($as.Count -ne 1 -or $original.Process -ne $as[0].record.identity){throw 'Original A capture association unavailable'}
       $null=Get-LiveContactDenialPassiveRequest $data.Scenario $original
    }
 }
 $scriptPin=if($Role -ceq 'Host'){'-'}else{$data.ScriptSha256}
 $wire=[ordered]@{schema=1;kind='SupervisedContactDenial';run_label=$Context.runId;
    run=$s.Run;session=$s.Session;host=$s.HostProcess;capture=$AssignedCaptureIdentity;
    role=$Role;attempt=$Attempt;scope_token=$data.ScopeToken;host_pid=$hostPid;
    vector_sha256=$s.VectorSha256;script_sha256=$scriptPin}
 $values=@($wire.Values|ForEach-Object {
    if($_ -is [IFormattable]){$_.ToString($null,[Globalization.CultureInfo]::InvariantCulture)}else{[string]$_}
 })
 if(@($values|Where-Object {$_ -match '[|\r\n]'}).Count){throw 'Original child metadata delimiter differs'}
 $text=$values -join '|'
 if([Text.Encoding]::UTF8.GetByteCount($text) -gt 2048){throw 'Original child metadata exceeds bound'}
 $Environment[$field]=$text
 # Allocation association only; not a started child, observation or closed lifetime.
 $data.Associations.Add([ordered]@{Role=$Role;Attempt=$Attempt;Capture=$AssignedCaptureIdentity;HostCapture=$s.HostProcess;ScopeToken=$data.ScopeToken;Started=$null;Terminal=$null;Drain=$null})
}