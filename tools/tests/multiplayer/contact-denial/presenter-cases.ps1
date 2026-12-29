#Requires -Version 7.2
# Definitions only. Every case builds a fresh fixture in its own script scope.
. "$PSScriptRoot/joined-cases.ps1"

. "$PSScriptRoot/presenter.ps1"
function New-PresenterFixture {
    $encounter=New-ContactQpcFixture
    $external=[Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($encounter,30))
    $external.Journal=$encounter.Journal
    $external.Scripts[0].Bytes=[byte[]]$external.Scripts[0].Bytes
    $children=@{}
    $nativePids=@{Host=9u;'A:1'=11u;'B:1'=12u}
    $processes=@{Host=9L;'A:1'=11L;'B:1'=12L}
    $sources=@{Host='synthetic-host';'A:1'='synthetic-A-lines';'B:1'='synthetic-B-lines'}
    foreach ($participant in 'Host','A:1','B:1') {
        $children[$participant]=@{Participant=$participant;Process=$processes[$participant];NativePid=$nativePids[$participant]
            CaptureRef=$sources[$participant];IncarnationRef="toy-incarnation-$participant"}
    }
    $argsForJoin=@{Inputs=$external;WindowsInstance=99UL;Lifetime=@{Children=$children}}
    foreach ($role in 'A','B') {
        $aClient=$role -ceq 'A'
        $refs=$external.Evidence.QpcOrder[$role]
        foreach ($key in 'Process','Epoch','FirstOfferCount','AdditionalBaselines') { $refs.Remove($key) }
        foreach ($sample in @($refs.Baseline,$refs.FirstOffer)) {
            if (!$sample) { continue }
            foreach ($key in @($sample.Keys)) {
                if ($key -cnotin 'DomainRef','StreamRef','SampleRef','RecordRef','Line') { $sample.Remove($key) }
            }
        }
        $row=$external.Clients[$role].Rows[0]
        $row.positionMm=@(-100,0,0); $row.owner=$null; $row.revision=0L; $row.contacts=0L
        $receipt=@{
            binding=@{run=81UL;session=82UL;windows_instance=99UL;host_process=9u;role=$role
                attempt=1u;client_process=12u;script_sha256=$null}
            frequency=10000000L;additional_baselines=0UL;first_offer=$null
            baseline=@{epoch=2UL;view_installed=$true;counter=@{raw=100L;lower=99L;upper=101L}
                state=@{tick=1024UL;body_id=17UL;position_mm=[int[]]@(-100,0,0);owner=$null;revision=0UL;contacts=0u}}
        }
        if ($aClient) {
            $receipt.binding.client_process=11u
            $receipt.binding.script_sha256=[Security.Cryptography.SHA256]::HashData($external.Scripts[0].Bytes)
            $receipt.baseline.epoch=1UL
            $receipt.baseline.state.tick=695UL
            $receipt.first_offer=@{after_tick=1024UL;confirmed_tick=1024UL;writer_returned=$true
                intent=@{epoch=1UL;sequence=1UL;target_tick=1030UL;action='Take'}
                counter=@{raw=103L;lower=102L;upper=104L}}
        }
        $argsForJoin[$role]=@{result=@{Ok=$null};receipt=$receipt}
    }
    $argsForJoin
}

function Refuse-Presenter($name,$reason,[scriptblock]$change) {
    $case=New-PresenterFixture
    $pa=$case.A.receipt; $pb=$case.B.receipt; $order=$case.Inputs.Evidence.QpcOrder
    & $change
    $actual=try { $null=Compare-ContactPresenterRuns @case; 'accepted' } catch { $_.Exception.Message }
    if ($actual -cne $reason) { throw "$name unexpected outcome: $actual" }
    "PASS presenter-$name"
}

function New-ToyContactScenarioInputs {
    $native=New-PresenterFixture
    $facts=$native.Inputs
    $orderedSource=$facts.Evidence.QpcOrder
    $selection=@{Mode='ContactDenial';Addon='movement-rust';RunId='synthetic-81';Run=81L;Session=82L;HostProcess=9L
        PlayerA=[long]$facts.Binding.Roles.A.Player;PlayerB=[long]$facts.Binding.Roles.B.Player;WindowsInstance=99UL
        StartupRef='toy-review';OwnerReleaseRef='toy-owner';SlotReviewRef='synthetic-independent-slot-review'
        QpcDomainRef='synthetic-boot-run-domain';VectorSha256='2C32DB2D3B2A470E2C0C2B80F50B1FE94730DC5F424DB4ECC7E69ADF902A6C10'}
    $captureRef='toy-original-closed-capture'
    $lifetime=@{
        RunId='synthetic-81'; Run=81L; Session=82L; CaptureRef=$captureRef
        ReviewRef='toy-lifetime-review'; LauncherRef='toy-native-launcher'; ScopeRef='toy-local-scope'
        StartRef='toy-launcher-start'; ContinuityRef='toy-launcher-continuity'
        TerminalRef='toy-launcher-terminal'; DrainRef='toy-launcher-drain'; Children=@{}
    }
    $captures=@{
        Host=$facts.Anchor.HostObservationRef; 'A:1'=$facts.Evidence.OriginalLines.A.SourceRef
        'B:1'=$facts.Evidence.OriginalLines.B.SourceRef
    }
    $processes=@{Host=9L; 'A:1'=11L; 'B:1'=12L}
    foreach ($role in 'Host','A:1','B:1') {
        $lifetime.Children[$role]=@{
            Participant=$role; Process=$processes[$role]; NativePid=$native.Lifetime.Children[$role].NativePid; LauncherRef='toy-native-launcher'
            IncarnationRef="toy-incarnation-$role"; CaptureRef=$captures[$role]
            StartRef="toy-start-$role"; TerminalRef="toy-terminal-$role"; DrainRef="toy-drain-$role"
        }
    }
    $scope=@{
        RunId='synthetic-81'; Run=81L; Session=82L; CaptureRef=$captureRef
        ObservationRef='toy-distinct-scope-observation'; LifetimeReviewRef='toy-lifetime-review'
        LauncherRef='toy-native-launcher'; ScopeRef='toy-local-scope'; Captures=$captures
        Platform='Windows'; Clock='QPC'; DomainRef='synthetic-boot-run-domain'; WindowsInstance=99UL
    }
    $orderedSource.Domain.Remove('VerifiedSameBoot')
    $observedA=@{RunId='synthetic-81';Participant='A:1';Slot=1L;Player=$selection.PlayerA;Process=11L
        SlotReviewRef=$selection.SlotReviewRef;SlotWitnessRef=$orderedSource.A.SlotWitnessRef
        ScriptSha256=$facts.Scripts[0].Sha256}
    @{
        Selection=$selection; Anchor=$facts.Anchor; OriginalA=$observedA
        Closure=@{CaptureRef=$captureRef;Lifetime=$lifetime;SharedScope=$scope;Inputs=$facts;A=$native.A;B=$native.B}
    }
}
function Confirm-ToyContactScenario($toy) {
    $scenario=New-LiveContactDenialScenario $toy.Selection $toy.Anchor
    Complete-LiveContactDenialScenario $scenario $toy.OriginalA $toy.Closure
}

function New-ToySlotProjection {
    $toy=New-ToyContactScenarioInputs
    $s=New-LiveContactDenialScenario $toy.Selection $toy.Anchor
    $header=@{kind='authorityCapture';schemaVersion=1;runId=$toy.Selection.Run;sessionId=$toy.Selection.Session;process=$toy.Selection.HostProcess}
    $registration=@{};$rows=@()
    foreach($role in 'A','B'){
        $native=$toy.Closure.Inputs.Binding.Roles[$role]
        $order=$toy.Closure.Inputs.Evidence.QpcOrder[$role]
        $registration[$role]=@{
            RunId=$toy.Selection.RunId;Participant="${role}:1";SlotReviewRef=$toy.Selection.SlotReviewRef
            SlotWitnessRef=$order.SlotWitnessRef;Process=$native.Process;Peer=$native.Peer;Epoch=$native.Epoch;Player=$native.Player
            SlotSequence=if($role -ceq 'A'){9007199254740993UL}else{9007199254740994UL}
            SlotTick=695L
        }
        $rows+=@{kind='gamePlayerSlot';sequence=([uint64]9007199254740993 + [uint64]$rows.Count)
            peer=$native.Peer;epoch=$native.Epoch;player=$native.Player;slot=([long]$rows.Count+1L);tick=695L}
    }
    $registration.A.ScriptSha256=$toy.OriginalA.ScriptSha256
    @{Scenario=$s;Header=$header;Registration=$registration;Rows=$rows;Closure=$toy.Closure}
}
function Get-ToyPassiveFromSlot($f){Get-LiveContactDenialPassiveRequestFromSlot $f.Scenario $f.Header @($f.Rows[0]) $f.Registration.A}

function New-ToyPeerProjection {
    $f=New-ToySlotProjection
    $f.Clients=@{}
    foreach($role in 'A','B') {
        $registration=$f.Registration[$role]
        $capture=$f.Closure.Inputs.Evidence.OriginalLines[$role].SourceRef
        $registration.ClientCaptureRef=$capture
        $registration.ConnectedRef="toy-original-connected-$role"
        $registration.ConnectedSequence=if($role -ceq 'A'){41L}else{18L}
        $registration.ConnectedElapsedNs=9007199254741250UL
        $registration.ConnectedLocalEntity=[uint64]::MaxValue
        $registration.ConnectedLocalId=if($role -ceq 'A'){9007199254740993UL}else{[uint64]::MaxValue}
        $f.Clients[$role]=@{
            Header=@{kind='capture';schemaVersion=1;role='client';runId=$f.Header.runId
                sessionId=$f.Header.sessionId;process=$registration.Process}
            CaptureRef=$capture
            ConnectedRef="toy-original-connected-$role"
            PeerRows=@(@{kind='gamePeerConnected';sequence=if($role -ceq 'A'){41L}else{18L}
                elapsedNs=9007199254741250UL;localEntity=[uint64]::MaxValue
                localId=if($role -ceq 'A'){9007199254740993UL}else{[uint64]::MaxValue}})
        }
    }
    $f.Rows[0].remoteId=9007199254740993UL
    $f.Rows[1].remoteId=[uint64]::MaxValue
    $f
}
function Get-ToyPassiveFromPeer($f) {
    Get-LiveContactDenialPassiveRequestFromPeer $f.Scenario $f.Header @($f.Rows[0]) $f.Registration.A $f.Clients.A
}
function Close-ToyFromPeers($f,$early) {
    Complete-LiveContactDenialScenarioFromPeers $f.Scenario $early $f.Header $f.Rows $f.Registration $f.Clients $f.Closure
}

function New-ToyContactCaller {
    $f=New-ToyPeerProjection
    $anchor=@{}+$f.Scenario.Anchor
    $anchor.Run=$f.Header.runId
    $anchor.Session=$f.Header.sessionId
    $anchor.HostProcess=$f.Header.process
    $plan=New-LiveContactDenialCallerPlan $f.Scenario.Selection $anchor
    $prefix=@{Header=$f.Header;SlotFacts=@($f.Rows[0]);Registration=$f.Registration.A;Client=$f.Clients.A}
    $closedEvidence=@{}+$f.Closure
    $closedEvidence.Remove('A')
    $closedEvidence.Remove('B')
    @{
        F=$f; Anchor=$anchor; Plan=$plan; Prefix=$prefix
        Closed=@{Header=$f.Header;SlotFacts=$f.Rows;Registrations=$f.Registration;Clients=$f.Clients;Evidence=$closedEvidence}
    }
}

function Assert-ContactScenarioRefusal($Name,$Reason,[scriptblock]$Change) {
    $toy=New-ToyContactScenarioInputs
    & $Change
    try { $null=Confirm-ToyContactScenario $toy } catch {
        if (!$_.Exception.Message.Contains($Reason)) { throw }
        "PASS contact-scenario-refused $Name"
        return
    }
    throw "Accepted $Name"
}

function Assert-ContactProjectionRefusal($Kind,$Name,$Reason,[scriptblock]$Change) {
    switch -CaseSensitive ($Kind) {
        'slot-projection' {
            $f=New-ToySlotProjection
            $gate=Get-ToyPassiveFromSlot $f
        }
        'peer-projection' {
            $f=New-ToyPeerProjection
            $early=Get-ToyPassiveFromPeer $f
        }
        'encounter-caller' {
            $c=New-ToyContactCaller
            $early=Get-LiveContactDenialCallerPassiveB $c.Plan $c.Prefix
        }
        default { throw "Unknown contact projection $Kind" }
    }
    try { $null=& $Change } catch {
        if (!$_.Exception.Message.Contains($Reason)) { throw }
        "PASS $($Kind)-refused $Name"
        return
    }
    throw "Accepted $Name"
}
