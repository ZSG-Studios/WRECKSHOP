# Reuse the registered joined fixture, retaining only independent source coordinates.
. "$PSScriptRoot/presenter.ps1"
function New-PresenterFixture {
    $external=[Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($inputs,30))
    $external.Journal=$inputs.Journal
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
            $receipt.baseline.state.tick=690UL
            $receipt.first_offer=@{after_tick=1024UL;confirmed_tick=1024UL;writer_returned=$true
                intent=@{epoch=1UL;sequence=1UL;target_tick=1030UL;action='Take'}
                counter=@{raw=103L;lower=102L;upper=104L}}
        }
        $argsForJoin[$role]=@{result=@{Ok=$null};receipt=$receipt}
    }
    $argsForJoin
}
$fixture=New-PresenterFixture
$joined=Compare-ContactPresenterRuns @fixture
if ($joined.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams' -or $joined.Authority.Count -ne 52 -or
    $joined.CueProjection.GuestVerdict -cne 'Missing-Daybreak' -or
    $joined.CausalEvidence.AOfferAfterTick -ne 1024 -or $joined.CausalEvidence.AOfferConfirmedTick -ne 1024 -or
    $joined.CausalEvidence.FirstOfferBounds.Lower -ne 102 -or $joined.CausalEvidence.BBaselineBounds.Upper -ne 101 -or
    $fixture.Inputs.Evidence.QpcOrder.A.Contains('Process')) { throw 'Unexpected presenter projection.' }
'PASS presenter-original-pair'
function Refuse-Presenter($name,$reason,[scriptblock]$change) {
    $case=New-PresenterFixture
    $pa=$case.A.receipt; $pb=$case.B.receipt; $order=$case.Inputs.Evidence.QpcOrder
    & $change
    $actual=try { $null=Compare-ContactPresenterRuns @case; 'accepted' } catch { $_.Exception.Message }
    if ($actual -cne $reason) { throw "$name unexpected outcome: $actual" }
    "PASS presenter-$name"
}
Refuse-Presenter failed-run 'A run failed: drain / B capture unavailable' {$case.A.result=@{Err='drain'};$case.B.receipt=$null}
Refuse-Presenter missing-result 'B run result unavailable' {$case.B.Remove('result')}
Refuse-Presenter missing-receipt 'A capture unavailable' {$case.A.receipt=$null}
Refuse-Presenter wrong-instance 'Original presenter binding differs: B' {$pb.binding.windows_instance=100UL}
Refuse-Presenter replacement 'Original presenter binding differs: A' {$pa.binding.attempt=2u}
Refuse-Presenter wrong-process 'Unavailable original slot or stream binding: A' {$pa.binding.client_process=12u}
Refuse-Presenter wrong-epoch 'Unavailable bound presenter sample: PreOffer' {$pa.first_offer.intent.epoch=2UL}
Refuse-Presenter wrong-slot 'Unavailable original slot or stream binding: B' {$order.B.Slot=1L}
Refuse-Presenter boot 'Unavailable independently verified Windows QPC domain.' {$order.Domain.VerifiedSameBoot=$false}
Refuse-Presenter prefilled 'Incomplete or unexpected presenter fields.' {$order.A.Baseline.Raw=100L}
Refuse-Presenter absent-clock 'Missing or mistyped presenter field: counter' {$pb.baseline.counter=$null}
Refuse-Presenter wrong-width 'Missing or mistyped presenter field: frequency' {$pa.frequency=10000000}
Refuse-Presenter extra-baseline 'Unavailable complete original presenter evidence: B' {$pb.additional_baselines=1UL}
Refuse-Presenter false-view 'Unavailable original installed baseline view: A' {$pa.baseline.view_installed=$false}
Refuse-Presenter wrong-position 'Original physical position differs: B' {$pb.baseline.state.position_mm[1]=1}
Refuse-Presenter wrong-owner 'Original physical baseline differs: A' {$pa.baseline.state.owner=71UL}
Refuse-Presenter wrong-script 'Unavailable original A first offer and passive B.' {$pa.binding.script_sha256[0]=$pa.binding.script_sha256[0] -bxor 1}
Refuse-Presenter unexpected-B 'Unexpected B script or offer.' {$pb.first_offer=$pa.first_offer}
Refuse-Presenter passive 'Unavailable original A first offer and passive B.' {$order.B.ObservedInputCount=1L}
Refuse-Presenter missing-first 'Incomplete or unexpected presenter fields.' {$pa.first_offer=$null}
Refuse-Presenter writer 'Unavailable original A first offer and passive B.' {$pa.first_offer.writer_returned=$false}
Refuse-Presenter eligibility 'Unavailable original A first offer and passive B.' {$pa.first_offer.after_tick=1023UL}
Refuse-Presenter confirmation 'Unavailable original A first offer and passive B.' {$pa.first_offer.confirmed_tick=1025UL}
Refuse-Presenter physical 'Unavailable matching original physical A offer.' {$case.Inputs.Evidence.OriginalLines.A.FirstOffer.Line=4L}
Refuse-Presenter bounds 'Unavailable exact retained QPC bounds.' {$pa.baseline.counter.lower=98L}
Refuse-Presenter overlap 'Unavailable strict baseline-before-offer QPC separation.' {$pb.baseline.counter=@{raw=101L;lower=100L;upper=102L}}
Refuse-Presenter missing-owner 'Original physical baseline differs: A' {$case.Inputs.Clients.A.Rows[0].Remove('owner')}
Refuse-Presenter untyped-position 'Original physical position differs: B' {$case.Inputs.Clients.B.Rows[0].positionMm[1]='0'}
Refuse-Presenter wrong-role 'Original presenter binding differs: B' {$pb.binding.role='A'}
Refuse-Presenter absent-script-B 'Incomplete or unexpected presenter fields.' {$pb.binding.Remove('script_sha256')}
Refuse-Presenter later-offer 'Unavailable original A first offer and passive B.' {$pa.first_offer.intent.sequence=2UL}
Refuse-Presenter incomplete-B 'Unavailable complete original presenter evidence: B' {$order.B.Complete=$false}
Refuse-Presenter both-errors 'A run failed: A-error / B run failed: B-error / B capture unavailable' {$case.A.result=@{Err='A-error'};$case.B.result=@{Err='B-error'};$case.B.receipt=$null}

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
$toy=New-ToyContactScenarioInputs
$scenario=New-LiveContactDenialScenario $toy.Selection $toy.Anchor
$expectedRows=@(
    '1024 1030 take'
    '1054 1060 right'
    '1055 1061 right'
    '1056 1062 right'
    '1057 1063 right'
    '1074 1080 left'
    '1075 1081 left'
    '1076 1082 left'
    '1094 1100 right'
    '1095 1101 right'
    '1096 1102 right'
    '1097 1103 right'
)
if ($scenario.ClientA.Slot -ne 1 -or $scenario.ClientA.Participant -cne 'A:1' -or
    [Text.Encoding]::ASCII.GetString($scenario.ClientA.Script.Bytes) -cne (($expectedRows -join [char]10)+[char]10) -or
    $scenario.Plan.FirstOfferTick -ne 1024 -or $scenario.Plan.FirstAuthorityTick -ne 1059 -or
    $scenario.Plan.FinalAuthorityTick -ne 1110) {
    throw 'Authored A bytes or original contact window changed.'
}
$passive=Get-LiveContactDenialPassiveRequest $scenario $toy.OriginalA
if ($passive.Participant -cne 'B:1' -or $passive.Slot -ne 2 -or $null -ne $passive.Script -or
    $scenario.ContainsKey('ClientB') -or $toy.OriginalA.Contains('Movement') -or $toy.OriginalA.Contains('Baseline')) {
    throw 'Passive B is not tied solely to original A assignment.'
}
'PASS contact-scenario-a-first-passive-b-without-motion-gate'
$closed=Complete-LiveContactDenialScenario $scenario $toy.OriginalA $toy.Closure
if ($toy.Closure.Inputs.Evidence.QpcOrder.Domain.Contains('VerifiedSameBoot') -or $closed.GuestVerdict -cne 'Missing-Daybreak' -or $closed.Physical.Authority.Count -ne 52 -or
    $closed.Physical.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams' -or
    $closed.Physical.CausalEvidence.AOfferConfirmedTick -ne 1024 -or
    $closed.Physical.CausalEvidence.BBaselineBounds.Upper -ne 101) {
    throw 'Physical contact evidence or independent guest requirement changed.'
}
'PASS contact-scenario-closed-presenter-with-separate-guest-hold'

# IDs deliberately differ from both the PIDs and their low 32 bits.
$wide=New-ToyContactScenarioInputs
$wideInputs=$wide.Closure.Inputs
$wideInputs.Journal=@{}+$wideInputs.Journal
$wideInputs.Journal.Header=@{}+$wideInputs.Journal.Header
$wide.Selection.HostProcess=5000000001L
$wideInputs.Binding.HostProcess=5000000001L
$wideInputs.Journal.Header.process=5000000001L
$wideInputs.Evidence.HostProcess=5000000001L
$wideInputs.Evidence.QpcOrder.Domain.HostProcess=5000000001L
$wide.Closure.Lifetime.Children.Host.Process=5000000001L
$wide.OriginalA.Process=5000000002L
$wideInputs.Evidence.OriginalLines.A.FirstOffer.Process=5000000002L
foreach ($role in 'A','B') {
    $capture=if ($role -ceq 'A') {5000000002L} else {5000000003L}
    $wideInputs.Binding.Roles[$role].Process=$capture
    $wideInputs.Clients[$role].Header.process=$capture
    $wideInputs.Evidence.OriginalLines[$role].Process=$capture
    $wide.Closure.Lifetime.Children["${role}:1"].Process=$capture
    foreach ($base in $wideInputs.Baselines) {
        if ($base.Participant -ceq "${role}:1") { $base.Process=$capture }
    }
}
$wideResult=Confirm-ToyContactScenario $wide
if ($wideResult.GuestVerdict -cne 'Missing-Daybreak' -or $wideResult.Physical.Authority.Count -ne 52 -or
    $wideResult.Physical.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams') { throw 'Wide capture correlation failed.' }
'PASS contact-scenario-distinct-PIDs-and-wide-captures'

$controls=[ordered]@{
    'missing Host PID'=@({$toy.Closure.Lifetime.Children.Host.Remove('NativePid')},'Original presenter child differs: Host')
    'wrong B PID'=@({$toy.Closure.Lifetime.Children['B:1'].NativePid=99u},'Unavailable original slot or stream binding: B')
    'wrong Host PID'=@({$toy.Closure.A.receipt.binding.host_process=55u},'Original presenter binding differs: A')
    'PID wrong width'=@({$toy.Closure.Lifetime.Children['A:1'].NativePid=11L},'Original presenter child differs: A:1')
    'capture wrong width'=@({$toy.Closure.Lifetime.Children.Host.Process=9u},'original Host capture association')
    'missing A capture'=@({$toy.Closure.Lifetime.Children['A:1'].Remove('Process')},'original A:1 capture association')
    'duplicate PID'=@({$toy.Closure.Lifetime.Children['B:1'].NativePid=11u},'Original presenter child differs: B:1')
    'zero Host PID'=@({$toy.Closure.Lifetime.Children.Host.NativePid=0u},'Original presenter child differs: Host')
    'swapped PIDs'=@({$c=$toy.Closure.Lifetime.Children;$c['A:1'].NativePid=12u;$c['B:1'].NativePid=11u},'Unavailable original slot or stream binding: A')
    'swapped captures'=@({$c=$toy.Closure.Lifetime.Children;$c['A:1'].Process=12L;$c['B:1'].Process=11L},'original A:1 capture association')
    'replacement B with same PID'=@({$toy.Closure.Lifetime.Children['B:1'].Participant='B:2'},'original B:1 capture association')
    'ordinary Full cannot select contact scenario'=@({$toy.Selection.Mode='Full'},'explicitly reviewed original')
    'selected trial cannot select contact scenario'=@({$toy.Selection.Mode='GameplayZero'},'explicitly reviewed original')
    'missing approved original startup'=@({$toy.Selection.Remove('StartupRef')},'StartupRef')
    'missing explicit owner release'=@({$toy.Selection.Remove('OwnerReleaseRef')},'OwnerReleaseRef')
    'missing original slot basis'=@({$toy.Selection.Remove('SlotReviewRef')},'SlotReviewRef')
    'missing independent QPC domain'=@({$toy.Selection.Remove('QpcDomainRef')},'QpcDomainRef')
    'insufficient original anchor lead'=@({$toy.Anchor.ObservedTick=701L},'300-tick')
    'B cannot precede original A assignment'=@({$toy.OriginalA=$null},'genuine original A assignment')
    'substituted A script'=@({$toy.OriginalA.ScriptSha256='A'*64},'exact script binding')
    'changed closed anchor'=@({$toy.Closure.Inputs=@{}+$toy.Closure.Inputs;$toy.Closure.Inputs.Anchor=@{}+$toy.Closure.Inputs.Anchor;$toy.Closure.Inputs.Anchor.AnchorTick=1001L},'same original closed pair')
    'missing genuine closed capture'=@({$toy.Closure.Remove('CaptureRef')},'same original closed pair')
    'missing genuine presenter receipt'=@({$toy.Closure.B.receipt=$null},'B capture unavailable')
    'boolean alone has no lifetime'=@({$toy.Closure.Remove('Lifetime');$toy.Closure.Inputs.Evidence.QpcOrder.Domain.VerifiedSameBoot=$true},'closed launcher lifetime')
    'missing actual shared scope'=@({$toy.Closure.Remove('SharedScope')},'separate observed Windows scope')
    'launcher continuity missing'=@({$toy.Closure.Lifetime.Remove('ContinuityRef')},'launcher lifetime ContinuityRef')
    'launcher closure does not match'=@({$toy.Closure.Lifetime.CaptureRef='different-closure'},'original run/session closure')
    'local Windows scope not independently observed'=@({$toy.Closure.SharedScope.ObservationRef=$toy.Closure.Lifetime.ReviewRef},'distinct observed Windows QPC scope')
    'reused token crossing scope'=@({$toy.Closure.SharedScope.ScopeRef='old-scope'},'distinct observed Windows QPC scope')
    'same token stale run'=@({$toy.Closure.SharedScope.Run=80L},'original run/session closure')
    'token not typed unsigned'=@({$toy.Closure.SharedScope.WindowsInstance=99L},'original instance token')
    'replacement token'=@({$toy.Closure.SharedScope.WindowsInstance=100UL},'original instance token')
    'zero observed token'=@({$toy.Closure.SharedScope.WindowsInstance=0UL},'original instance token')
    'same token wrong QPC domain'=@({$toy.Closure.SharedScope.DomainRef='foreign-domain'},'distinct observed Windows QPC scope')
    'retained QPC domain wrong Host'=@({$toy.Closure.Inputs.Evidence.QpcOrder.Domain.HostProcess=19L},'distinct observed Windows QPC scope')
    'contradictory same boot'=@({$toy.Closure.Inputs.Evidence.QpcOrder.Domain.VerifiedSameBoot=$false},'contradictory same-boot evidence')
    'original B missing'=@({$toy.Closure.Lifetime.Children.Remove('B:1')},'original Host, A:1 and B:1')
    'different launcher owner'=@({$toy.Closure.Lifetime.Children['B:1'].LauncherRef='other-launcher'},'original B:1 capture association')
    'process replaced'=@({$toy.Closure.Lifetime.Children['B:1'].Process=42L},'original B:1 capture association')
    'scope missing the retained original B capture'=@({$toy.Closure.SharedScope.Captures['B:1']='B-replacement'},'original B:1 capture association')
    'native incarnation aliases A'=@({$toy.Closure.Lifetime.Children['B:1'].IncarnationRef=$toy.Closure.Lifetime.Children['A:1'].IncarnationRef},'incarnations and captures must be distinct')
    'native Host startup missing'=@({$toy.Closure.Lifetime.Children.Host.Remove('StartRef')},'original Host StartRef')
    'original A terminal missing'=@({$toy.Closure.Lifetime.Children['A:1'].Remove('TerminalRef')},'original A:1 TerminalRef')
    'original B drain missing'=@({$toy.Closure.Lifetime.Children['B:1'].Remove('DrainRef')},'original B:1 DrainRef')
    'platform array'=@({$toy.Closure.SharedScope.Platform=@('Windows')},'distinct observed Windows QPC scope')
    'clock array'=@({$toy.Closure.SharedScope.Clock=@('QPC')},'distinct observed Windows QPC scope')
    'run ID array'=@({$toy.Closure.Lifetime.RunId=@($toy.Selection.RunId)},'original run/session closure')
    'participant array'=@({$toy.Closure.Lifetime.Children['B:1'].Participant=@('B:1')},'original B:1 capture association')
    'launcher closure reference array'=@({$toy.Closure.SharedScope.CaptureRef=@($toy.Closure.CaptureRef)},'original run/session closure')
    'same scope reference array'=@({$toy.Closure.SharedScope.ScopeRef=@($toy.Closure.Lifetime.ScopeRef)},'distinct observed Windows QPC scope')
    'mixed role capture reference array'=@({$toy.Closure.SharedScope.Captures['B:1']=@($toy.Closure.Lifetime.Children['B:1'].CaptureRef,'foreign-stream')},'original B:1 capture association')
    'single Host capture map array'=@({$toy.Closure.SharedScope.Captures.Host=@($toy.Anchor.HostObservationRef)},'original Host capture association')
    'original B stream reference array'=@({$toy.Closure.Inputs.Evidence.OriginalLines.B.SourceRef=@($toy.Closure.Inputs.Evidence.OriginalLines.B.SourceRef)},'original B:1 capture association')
    'original Host reference array'=@({$toy.Closure.Inputs.Anchor=@{}+$toy.Closure.Inputs.Anchor;$toy.Closure.Inputs.Anchor.HostObservationRef=@($toy.Anchor.HostObservationRef)},'same original closed pair')
    'domain platform array'=@({$toy.Closure.Inputs.Evidence.QpcOrder.Domain.Platform=@('Windows')},'distinct observed Windows QPC scope')
    'domain clock array'=@({$toy.Closure.Inputs.Evidence.QpcOrder.Domain.Clock=@('QPC')},'distinct observed Windows QPC scope')
    'domain run ID array'=@({$toy.Closure.Inputs.Evidence.QpcOrder.Domain.RunId=@($toy.Selection.RunId)},'distinct observed Windows QPC scope')
    'original baseline order reference array'=@({$toy.Closure.Inputs.Evidence.BaselineOrderRef=@($toy.Selection.QpcDomainRef)},'distinct observed Windows QPC scope')
    'child launcher reference array'=@({$toy.Closure.Lifetime.Children['A:1'].LauncherRef=@($toy.Closure.Lifetime.LauncherRef)},'original A:1 capture association')
    'child capture reference array'=@({$toy.Closure.Lifetime.Children['A:1'].CaptureRef=@($toy.Closure.Lifetime.Children['A:1'].CaptureRef)},'original A:1 capture association')
    'domain reference array'=@({$toy.Closure.SharedScope.DomainRef=@($toy.Selection.QpcDomainRef)},'distinct observed Windows QPC scope')
    'scope reference whitespace'=@({$toy.Closure.SharedScope.ScopeRef=' '},'distinct observed Windows QPC scope')
    'selected mode array'=@({$toy.Selection.Mode=@('ContactDenial')},'explicitly reviewed original')
    'original A participant array'=@({$toy.OriginalA.Participant=@('A:1')},'genuine original A assignment')
    'original A script reference array'=@({$toy.OriginalA.ScriptSha256=@($toy.OriginalA.ScriptSha256)},'exact script binding')
    'cross-domain presenter'=@({$toy.Closure.B.receipt.binding.windows_instance=100UL},'Original presenter binding differs')
}
foreach($control in $controls.GetEnumerator()){
    $toy=New-ToyContactScenarioInputs
    & $control.Value[0]
    try { $null=Confirm-ToyContactScenario $toy }
    catch {
        if(!$_.Exception.Message.Contains($control.Value[1])){throw}
        "PASS contact-scenario-refused $($control.Key)"
        continue
    }
    throw "Accepted $($control.Key)"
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
$f=New-ToySlotProjection
$gate=Get-ToyPassiveFromSlot $f
if ($gate.ClientB.Participant -cne 'B:1' -or $null -ne $gate.ClientB.Script -or
    $gate.OriginalA.SlotWitnessRef -cne $f.Registration.A.SlotWitnessRef -or
    $gate.OriginalA.Fact.sequence -ne 9007199254740993UL) {throw 'Original retained A slot projection changed.'}
$closed=Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
if ($closed.Physical.Authority.Count -ne 52 -or $closed.GuestVerdict -cne 'Missing-Daybreak') {throw 'Closed original slot pair changed.'}
'PASS slot-projection-original-prefix-and-closed-pair'

$f.Rows[0].peer=[uint64]::MaxValue
$f.Registration.A.Peer=[uint64]::MaxValue
$f.Registration.A.SlotTick=9007199254741003UL
$f.Rows[0].tick=9007199254741003UL
$wide=Get-ToyPassiveFromSlot $f
if($wide.OriginalA.Fact.peer -isnot [uint64] -or $wide.OriginalA.Fact.peer -ne [uint64]::MaxValue -or
   $wide.OriginalA.Fact.tick -ne 9007199254741003UL){throw 'Native UInt64 width was lost.'}
'PASS slot-projection-preserves-native-width'

$slotControls=[ordered]@{
    'missing A slot'=@({Get-LiveContactDenialPassiveRequestFromSlot $f.Scenario $f.Header @() $f.Registration.A},'exactly one')
    'duplicate A slot'=@({Get-LiveContactDenialPassiveRequestFromSlot $f.Scenario $f.Header @($f.Rows[0],$f.Rows[0]) $f.Registration.A},'exactly one')
    'foreign Host header'=@({$f.Header.process++;Get-ToyPassiveFromSlot $f},'Host header identity')
    'replacement A epoch'=@({$f.Rows[0].epoch++;Get-ToyPassiveFromSlot $f},'match original A:1')
    'unlinked A capture'=@({$f.Registration.A.Remove('Peer');Get-ToyPassiveFromSlot $f},'match original A:1')
    'missing retained witness'=@({$f.Registration.A.Remove('SlotWitnessRef');Get-ToyPassiveFromSlot $f},'SlotWitnessRef')
    'stale A tick'=@({$f.Rows[0].tick=1L;Get-ToyPassiveFromSlot $f},'match original A:1')
    'text tick'=@({$f.Rows[0].tick='695';Get-ToyPassiveFromSlot $f},'gamePlayerSlot tick')
    'missing independently retained sequence'=@({$f.Registration.A.Remove('SlotSequence');Get-ToyPassiveFromSlot $f},'occurrence differs for A:1')
    'missing independently retained tick'=@({$f.Registration.A.Remove('SlotTick');Get-ToyPassiveFromSlot $f},'occurrence differs for A:1')
    'wrapped independently retained sequence'=@({$f.Registration.A.SlotSequence=@(9007199254740993UL);Get-ToyPassiveFromSlot $f},'occurrence differs for A:1')
    'narrowed independently retained tick'=@({$f.Registration.A.SlotTick=[uint32]695;Get-ToyPassiveFromSlot $f},'occurrence differs for A:1')
    'negative independently retained tick'=@({$f.Registration.A.SlotTick=-1L;Get-ToyPassiveFromSlot $f},'occurrence differs for A:1')
    'unchanged witness with native sequence 40 to 41'=@({
        $f.Registration.A.SlotSequence=40L; $f.Rows[0].sequence=41L
        Get-ToyPassiveFromSlot $f
    },'occurrence differs for A:1')
    'unchanged witness with native tick increment above 2^53'=@({
        $f.Registration.A.SlotTick=9007199254741250UL; $f.Rows[0].tick=9007199254741251UL
        Get-ToyPassiveFromSlot $f
    },'occurrence differs for A:1')
    'changed closed A row with preserved occurrence witness'=@({
        $f.Rows[0].sequence=9007199254740992UL
        Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
    },'occurrence differs for A:1')
    'changed closed B row with preserved occurrence witness'=@({
        $f.Rows[1].tick=696L
        Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
    },'occurrence differs for B:1')
    'missing independent closed B sequence'=@({
        $f.Registration.B.Remove('SlotSequence')
        Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
    },'occurrence differs for B:1')
    'wrong loaded script'=@({$f.Registration.A.ScriptSha256='A'*64;Get-ToyPassiveFromSlot $f},'exact script binding')
    'closed A slot row changed'=@({
        $f.Registration.A.SlotSequence=9007199254740992UL
        $f.Rows[0].sequence=9007199254740992UL
        Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
    },'original A slot fact changed')
    'aliased B capture'=@({
        $f.Registration.B.Process=$f.Registration.A.Process
        Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
    },'aliases an original')
    'replacement B not the closed original'=@({
        $f.Registration.B.Process=8800L
        Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
    },'presenter association differs')
}
foreach($case in $slotControls.GetEnumerator()){
    $f=New-ToySlotProjection
    $gate=Get-ToyPassiveFromSlot $f
    try {$null=& $case.Value[0]}
    catch {
        if(!$_.Exception.Message.Contains($case.Value[1])){throw}
        "PASS slot-projection-refused $($case.Key)"
        continue
    }
    throw "Accepted $($case.Key)"
}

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
$f=New-ToyPeerProjection
$early=Get-ToyPassiveFromPeer $f
$closed=Close-ToyFromPeers $f $early
if($early.ClientB.Participant -cne 'B:1' -or $null -ne $early.ClientB.Script -or
    $early.OriginalPeer.localId -isnot [uint64] -or $early.OriginalPeer.localId -ne 9007199254740993UL -or
    $early.OriginalPeer.localEntity -ne [uint64]::MaxValue -or $early.OriginalPeer.sequence -ne 41UL -or
    $early.OriginalPeer.ConnectedRef -cne 'toy-original-connected-A' -or $early.OriginalA.Fact.tick -ne 695L -or
    $closed.Physical.Authority.Count -ne 52 -or $closed.GuestVerdict -cne 'Missing-Daybreak') {
    throw 'Original Connected association or existing closed verdict changed.'
}
'PASS peer-projection-original-prefix-and-closed-pair'

$peerControls=[ordered]@{
    'early missing row'=@({$f.Clients.A.PeerRows=@();Get-ToyPassiveFromPeer $f},'one unambiguous original A:1')
    'early duplicate row'=@({$f.Clients.A.PeerRows+= $f.Clients.A.PeerRows[0];Get-ToyPassiveFromPeer $f},'one unambiguous original A:1')
    'early ambiguous alone'=@({$f.Clients.A.PeerRows[0].kind='gamePeerAmbiguous';Get-ToyPassiveFromPeer $f},'one unambiguous original A:1')
    'wrong client role'=@({$f.Clients.A.Header.role='authority';Get-ToyPassiveFromPeer $f},'capture header differs')
    'cross run'=@({$f.Clients.A.Header.runId++;Get-ToyPassiveFromPeer $f},'capture association differs')
    'cross session'=@({$f.Clients.A.Header.sessionId++;Get-ToyPassiveFromPeer $f},'capture association differs')
    'foreign process'=@({$f.Clients.A.Header.process=$f.Registration.B.Process;Get-ToyPassiveFromPeer $f},'capture association differs')
    'foreign stream'=@({$f.Clients.A.CaptureRef=$f.Clients.B.CaptureRef;Get-ToyPassiveFromPeer $f},'capture association differs')
    'missing independent ref'=@({$f.Registration.A.Remove('ConnectedRef');Get-ToyPassiveFromPeer $f},'Connected reference differs')
    'missing independent occurrence'=@({$f.Registration.A.Remove('ConnectedSequence');Get-ToyPassiveFromPeer $f},'Invalid original Connected sequence')
    'same reference substituted sequence'=@({$f.Clients.A.PeerRows[0].sequence=42L;Get-ToyPassiveFromPeer $f},'occurrence differs: sequence')
    'same reference substituted elapsed'=@({$f.Clients.A.PeerRows[0].elapsedNs=9007199254741251UL;Get-ToyPassiveFromPeer $f},'occurrence differs: elapsedNs')
    'wrapped local entity'=@({$f.Clients.A.PeerRows[0].localEntity=@([uint64]::MaxValue);Get-ToyPassiveFromPeer $f},'Invalid original Connected localEntity')
    'narrowed local ID'=@({$f.Clients.A.PeerRows[0].localId=[uint32]1;Get-ToyPassiveFromPeer $f},'Invalid original Connected localId')
    'adjacent wide remote ID'=@({$f.Rows[0].remoteId=9007199254740992UL;Get-ToyPassiveFromPeer $f},'Host slot remoteId')
    'missing remote ID'=@({$f.Rows[0].Remove('remoteId');Get-ToyPassiveFromPeer $f},'Host slot remoteId')
    'early A replaced Host slot'=@({$f.Rows[0].sequence=9007199254740992UL;Get-ToyPassiveFromPeer $f},'slot witness occurrence differs for A:1')
    'late A ambiguity'=@({$f.Clients.A.PeerRows+=@{kind='gamePeerAmbiguous'};Close-ToyFromPeers $f $early},'one unambiguous original A:1')
    'late B ambiguity'=@({$f.Clients.B.PeerRows+=@{kind='gamePeerAmbiguous'};Close-ToyFromPeers $f $early},'one unambiguous original B:1')
    'closed A occurrence substituted despite consistent retained input'=@({
        $f.Clients.A.PeerRows[0].sequence=42L;$f.Registration.A.ConnectedSequence=42L;Close-ToyFromPeers $f $early
    },'Closed original A Connected occurrence changed: sequence')
    'closed B source substituted despite consistent retained input'=@({
        $f.Clients.B.CaptureRef='toy-replacement-b';$f.Registration.B.ClientCaptureRef='toy-replacement-b';Close-ToyFromPeers $f $early
    },'original presenter capture references')
    'closed B reused A remote identity'=@({
        $f.Clients.B.PeerRows[0].localId=9007199254740993UL
        $f.Registration.B.ConnectedLocalId=9007199254740993UL
        $f.Rows[1].remoteId=9007199254740993UL
        Close-ToyFromPeers $f $early
    },'aliases an original')
    'closed B reused witness alias'=@({
        $f.Clients.B.ConnectedRef='TOY-ORIGINAL-CONNECTED-A';$f.Registration.B.ConnectedRef='TOY-ORIGINAL-CONNECTED-A'
        Close-ToyFromPeers $f $early
    },'aliases an original')
    'closed B slot tick substitution'=@({$f.Rows[1].tick=696L;Close-ToyFromPeers $f $early},'slot witness occurrence differs for B:1')
}
foreach($case in $peerControls.GetEnumerator()){
    $f=New-ToyPeerProjection
    $early=Get-ToyPassiveFromPeer $f
    try {$null=& $case.Value[0]}
    catch {
        if(!$_.Exception.Message.Contains($case.Value[1])){throw}
        "PASS peer-projection-refused $($case.Key)"
        continue
    }
    throw "Accepted $($case.Key)"
}


$earlyScalarControls=[ordered]@{
    'early peer CaptureRef'=@('OriginalPeer','CaptureRef','Closed Connected pair')
    'early peer ConnectedRef'=@('OriginalPeer','ConnectedRef','Closed Connected pair')
    'early slot RunId'=@('OriginalA','RunId','early original assignment')
    'early slot Participant'=@('OriginalA','Participant','early original assignment')
    'early slot Process'=@('OriginalA','Process','early original assignment')
    'early slot Player'=@('OriginalA','Player','early original assignment')
    'early slot Slot'=@('OriginalA','Slot','early original assignment')
    'early slot SlotReviewRef'=@('OriginalA','SlotReviewRef','early original assignment')
    'early slot SlotWitnessRef'=@('OriginalA','SlotWitnessRef','early original assignment')
    'early slot ScriptSha256'=@('OriginalA','ScriptSha256','early original assignment')
}
foreach($case in $earlyScalarControls.GetEnumerator()){
    $f=New-ToyPeerProjection
    $early=Get-ToyPassiveFromPeer $f
    $snapshot=$early[$case.Value[0]]
    $field=$case.Value[1]
    $snapshot[$field]=@($snapshot[$field])
    try {$null=Close-ToyFromPeers $f $early}
    catch {
        if(!$_.Exception.Message.Contains($case.Value[2])){throw}
        "PASS peer-projection-refused wrapped $($case.Key)"
        continue
    }
    throw "Accepted wrapped $($case.Key)"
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
$c=New-ToyContactCaller
$early=Get-LiveContactDenialCallerPassiveB $c.Plan $c.Prefix
$result=Complete-LiveContactDenialCaller $c.Plan $early $c.Closed $c.F.Closure.A $c.F.Closure.B
$offerLines=[Text.Encoding]::ASCII.GetString($c.Plan.ClientA.Script.Bytes).TrimEnd([char]10).Split([char]10)
if ($offerLines.Length -ne 12 -or $early.ClientB.Participant -cne 'B:1' -or $null -ne $early.ClientB.Script -or
    $result.Physical.Authority.Count -ne 52 -or $result.GuestVerdict -cne 'Missing-Daybreak') {
    throw 'Contact caller changed the authored script, passive request or closed verdict.'
}
'PASS encounter-caller-authored-A-passive-B-and-closed-original-readbacks'

$callerControls=[ordered]@{
    'foreign original Host anchor'=@({$c.Anchor.HostProcess++;New-LiveContactDenialCallerPlan $c.Plan.Selection $c.Anchor},'anchor identity differs: HostProcess')
    'wrapped original Run'=@({$c.Anchor.Run=@($c.Anchor.Run);New-LiveContactDenialCallerPlan $c.Plan.Selection $c.Anchor},'anchor identity differs: Run')
    'missing A projection'=@({Get-LiveContactDenialCallerPassiveB $c.Plan $null},'prefix unavailable')
    'B substituted for A'=@({$c.Prefix.Client=$c.F.Clients.B;Get-LiveContactDenialCallerPassiveB $c.Plan $c.Prefix},'capture association differs')
    'no A readback'=@({Complete-LiveContactDenialCaller $c.Plan $early $c.Closed $null $c.F.Closure.B},'Both original completed')
    'no B readback'=@({Complete-LiveContactDenialCaller $c.Plan $early $c.Closed $c.F.Closure.A $null},'Both original completed')
    'aliased readback'=@({Complete-LiveContactDenialCaller $c.Plan $early $c.Closed $c.F.Closure.A $c.F.Closure.A},'Original presenter binding differs')
    'missing independent closure'=@({$c.Closed.Evidence.Remove('Lifetime');Complete-LiveContactDenialCaller $c.Plan $early $c.Closed $c.F.Closure.A $c.F.Closure.B},'closed launcher lifetime')
    'embedded substitute readback'=@({$c.Closed.Evidence.B=$c.F.Closure.B;Complete-LiveContactDenialCaller $c.Plan $early $c.Closed $c.F.Closure.A $c.F.Closure.B},'separate original completed')
}
foreach($case in $callerControls.GetEnumerator()){
    $c=New-ToyContactCaller
    $early=Get-LiveContactDenialCallerPassiveB $c.Plan $c.Prefix
    try {$null=& $case.Value[0]}
    catch {
        if(!$_.Exception.Message.Contains($case.Value[1])){throw}
        "PASS encounter-caller-refused $($case.Key)"
        continue
    }
    throw "Accepted $($case.Key)"
}
