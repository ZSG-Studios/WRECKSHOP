$ErrorActionPreference='Stop'
$tools=(Resolve-Path "$PSScriptRoot/../..").Path
. "$tools/live/session/full-plan.ps1"
. "$tools/live/scenarios/input.ps1"
. "$tools/live/scenarios/full-display.ps1"
. "$tools/live/session/full-display-review.ps1"
# The four source inputs are the actual installed public files.
$utf=[Text.UTF8Encoding]::new($false,$true)
$scenarioBytes=[IO.File]::ReadAllBytes((Join-Path $tools 'live/scenarios/first-playable.psd1'))
$plannerBytes=[IO.File]::ReadAllBytes((Join-Path $tools 'live/scenarios/plan.ps1'))
$inputBytes=[IO.File]::ReadAllBytes((Join-Path $tools 'live/scenarios/input.ps1'))
$expectedBytes=[IO.File]::ReadAllBytes((Join-Path $tools 'tests/multiplayer/expected.psd1'))
# RP52 toy inputs retained verbatim. Line wraps are only for readability.
$receiptSha256 = '91D608F7F87688510B0E7B36365899BDF651ED17F20F3F94C5017DE9BB8216F5'
$annotationSha256 = '3D04B24333390B66EA4307EA8DEAD838659A649FC1BDE6C4BD34B707E18D1D2F'
$receiptJson = @'
{"Schema":1,"Mode":"Full","AnchorTick":3000,"AnchorSourceTick":300,"AnchorLeadTicks":2700,
"ScratchDirectory":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic",
"ScenarioSha256":"71925F8791A25B3FFA221246EC30FD965DDEBFB7650C060CAA31BABE9C72CCC7",
"PlannerSha256":"F57B45E55D4F140EF92A3B0B5335E5C0991C527BD70400AE4EF75E57B48DEB06",
"InputSha256":"6439D21CA7DC98C8FBE012DB7F101994743CA3B52F0E6E2C6E0450F01B01FE54",
"ExpectedSha256":"1F10D9FA5DE7F553E5071427FD91A59FF7401ABD5474738ABA0AECAD9EC76FE4",
"Pins":{"Commit":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
"ArtifactSha256":{"client":"1111111111111111111111111111111111111111111111111111111111111111","worker":"3333333333333333333333333333333333333333333333333333333333333333","server":"2222222222222222222222222222222222222222222222222222222222222222","module":"4444444444444444444444444444444444444444444444444444444444444444"},
"HookSha256":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","ProtocolSha256":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"},
"Scripts":{"A:1":{"Sha256":"5555FB3E97D49ABB2056F0A3E8245A065D075307C781BE114ED0835D64DE51E3","Path":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\A.txt","Role":"A"},
"B:1":{"Sha256":"6C5CB9B3105184DC86586B9B7AAA6244DD0103FC760A35A0171E236E23B2B07E","Path":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\B.txt","Role":"B"},
"B:2":{"Sha256":"A79B6D6D3965BCAE0BFE8E2EB69B9F620C43EA1D60C1C03BAD2136F8EF9CC23E","Path":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\BClean.txt","Role":"BClean"}}}
'@
$annotationJson = @'
{"ProtocolSha256":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB","ConnectionHooksSha256":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","Experience":"movement","SchemaVersion":1,"Subject":"experiences/movement/multiplayer","AnchorTick":3000,"BeforeB":"a-exit",
"BlankSteps":[{"Action":"Start","Attempt":1,"Role":"Blank"},
{"Action":"Wait","Signal":"blank-menu-camera","Role":"Blank"},
{"Mode":"Clean","Action":"Stop","Attempt":1,"Role":"Blank"}],"Commit":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
"Steps":[{"Action":"Start","Role":"Host"},
{"Action":"Wait","Signal":"host-ready","Role":"Host"},
{"Script":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\A.txt","Role":"A","Attempt":1,"Participant":"A:1","ScriptSha256":"5555FB3E97D49ABB2056F0A3E8245A065D075307C781BE114ED0835D64DE51E3","Player":"A","Action":"Start"},
{"Action":"Wait","Signal":"a-baseline","Role":"A"},
{"Action":"Wait","Signal":"a-entry","Role":"A"},
{"Action":"Wait","Signal":"a-held-inside","Role":"A"},
{"Action":"Wait","Signal":"a-exit","Role":"A"},
{"Script":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\B.txt","Role":"B","Attempt":1,"Participant":"B:1","ScriptSha256":"6C5CB9B3105184DC86586B9B7AAA6244DD0103FC760A35A0171E236E23B2B07E","Player":"B","Action":"Start"},
{"Action":"Wait","Signal":"b-first-join","Role":"B"},
{"Action":"Wait","Signal":"b-entry","Role":"Host"},
{"Action":"Wait","Signal":"b-exit","Role":"Host"},
{"Action":"Wait","Signal":"contention-a","Role":"Host"},
{"Action":"Wait","Signal":"contention-b","Role":"Host"},
{"Action":"Wait","Signal":"repeated-input","Role":"Host"},
{"BeforeTick":4120,"Action":"Control","Provider":"Daybreak","Control":"addon-disabled","Role":"Host"},
{"Action":"Wait","Signal":"addon-disabled","Role":"Host"},
{"BeforeTick":4200,"Action":"Control","Provider":"Daybreak","Control":"movement-denied","Role":"Host"},
{"Action":"Wait","Signal":"movement-denied","Role":"Host"},
{"BeforeTick":4280,"Action":"Control","Provider":"Daybreak","Control":"position-hidden","Role":"Host"},
{"Action":"Wait","Signal":"position-hidden","Role":"Host"},
{"BeforeTick":4360,"Action":"Control","Provider":"Daybreak","Control":"contact-hidden","Role":"Host"},
{"Action":"Wait","Signal":"contact-hidden","Role":"Host"},
{"BeforeTick":4440,"Action":"Control","Provider":"Daybreak","Control":"grants-restored","Role":"Host"},
{"Action":"Wait","Signal":"grants-restored","Role":"Host"},
{"BeforeTick":4520,"Action":"Control","Provider":"Daybreak","Control":"expired-generation","Role":"Host"},
{"Action":"Wait","Signal":"expired-generation","Role":"Host"},
{"BeforeTick":4600,"Action":"Control","Provider":"Daybreak","Control":"bad-second-command","Role":"Host"},
{"Action":"Wait","Signal":"bad-second-command","Role":"Host"},
{"BeforeTick":4680,"Action":"Control","Provider":"Daybreak","Control":"bad-worker-reply","Role":"Host"},
{"Action":"Wait","Signal":"bad-worker-reply","Role":"Host"},
{"BeforeTick":4760,"Action":"Control","Provider":"Daybreak","Control":"worker-interrupted","Role":"Host"},
{"Action":"Wait","Signal":"worker-interrupted","Role":"Host"},
{"BeforeTick":4840,"Action":"Control","Provider":"Daybreak","Control":"fresh-worker-control","Role":"Host"},
{"Action":"Wait","Signal":"fresh-worker-control","Role":"Host"},
{"Role":"B","Attempt":1,"Mode":"Clean","Action":"Stop","BeforeTick":5020},
{"Action":"Wait","Signal":"b-clean-away","Role":"Host"},
{"Script":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\BClean.txt","Role":"BClean","Attempt":2,"Participant":"B:2","ScriptSha256":"A79B6D6D3965BCAE0BFE8E2EB69B9F620C43EA1D60C1C03BAD2136F8EF9CC23E","Player":"B","Action":"Start"},
{"Action":"Wait","Signal":"b-clean-rejoin","Role":"BClean"},
{"Action":"Wait","Signal":"b-holds-before-crash","Role":"Host"},
{"Role":"BClean","Attempt":2,"Mode":"Crash","Action":"Stop","BeforeTick":5780},
{"Action":"Wait","Signal":"b-crash-away","Role":"Host"},
{"Player":"B","Role":"BCrash","Attempt":3,"Participant":"B:3","Action":"Start"},
{"Action":"Wait","Signal":"b-crash-rejoin","Role":"BCrash"},
{"Role":"BCrash","Action":"Stop","Attempt":3,"Mode":"Clean"},
{"Role":"A","Action":"Stop","Attempt":1,"Mode":"Clean"},
{"Action":"Stop","Role":"Host","Mode":"Clean"}],
"ArtifactSha256":{"client":"1111111111111111111111111111111111111111111111111111111111111111","server":"2222222222222222222222222222222222222222222222222222222222222222","worker":"3333333333333333333333333333333333333333333333333333333333333333","module":"4444444444444444444444444444444444444444444444444444444444444444"},
"Scripts":{"A:1":{"Sha256":"5555FB3E97D49ABB2056F0A3E8245A065D075307C781BE114ED0835D64DE51E3","Path":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\A.txt"},
"B:1":{"Sha256":"6C5CB9B3105184DC86586B9B7AAA6244DD0103FC760A35A0171E236E23B2B07E","Path":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\B.txt"},
"B:2":{"Sha256":"A79B6D6D3965BCAE0BFE8E2EB69B9F620C43EA1D60C1C03BAD2136F8EF9CC23E","Path":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic\\scenario-inputs\\BClean.txt"}},
"FullDisplay":{"SchemaVersion":1,"AnchorTick":3000,"Requests":[{"Step":"HidePosition","PriorTick":4214,"WakeTick":4240,"BeforeTick":4280,"SampleTick":4294},
{"Step":"HideContact","PriorTick":4294,"WakeTick":4320,"BeforeTick":4360,"SampleTick":4376},
{"Step":"Restore","PriorTick":4376,"WakeTick":4400,"BeforeTick":4440,"SampleTick":4469}]},
"MinimumAnchorLeadTicks":300,
"Signals":{"host-ready":{"Stream":"trace","Kind":"HostReady","SourceRole":"Host"},
"blank-menu-camera":{"Kind":"BlankMenuCamera","SourceRole":"Blank"},
"a-baseline":{"Kind":"FirstBaseline","Attempt":1,"Stream":"stdout","SourceRole":"A","ByTick":3020},
"a-entry":{"Tick":3084,"Kind":"ConfirmedTick","Stream":"stdout","SourceRole":"A"},
"a-held-inside":{"Tick":3144,"Kind":"ConfirmedTick","Stream":"stdout","SourceRole":"A"},
"a-exit":{"Tick":3184,"Kind":"ConfirmedTick","Stream":"stdout","SourceRole":"A"},
"b-first-join":{"Kind":"FirstBaseline","Attempt":1,"Stream":"stdout","SourceRole":"B","ByTick":3784},
"b-entry":{"Tick":3864,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"b-exit":{"Tick":3912,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"contention-a":{"Tick":3984,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"contention-b":{"Tick":4054,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"repeated-input":{"Tick":4080,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"addon-disabled":{"Tick":4134,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"movement-denied":{"Tick":4214,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"position-hidden":{"Tick":4294,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"contact-hidden":{"Tick":4376,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"grants-restored":{"Tick":4469,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"expired-generation":{"Tick":4534,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"bad-second-command":{"Tick":4614,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"bad-worker-reply":{"Tick":4694,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"worker-interrupted":{"Tick":4774,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"fresh-worker-control":{"Tick":4854,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"b-clean-away":{"Tick":5054,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"b-clean-rejoin":{"Kind":"FirstBaseline","Attempt":2,"Stream":"stdout","SourceRole":"BClean","ByTick":5670},
"b-holds-before-crash":{"Tick":5744,"Kind":"ConfirmedTick","Stream":"trace","SourceRole":"Host"},
"b-crash-away":{"Tick":6474,"Kind":"ConfirmedTickAfterPeerExpiry","RequiresPeerExpiry":{"Player":"B","TimeoutSeconds":10,"Attempt":2,"BeforeTick":6440,"ProcessRole":"BClean"},
"Stream":"trace","SourceRole":"Host"},
"b-crash-rejoin":{"Kind":"FirstBaseline","Attempt":3,"Stream":"stdout","SourceRole":"BCrash","ByTick":7074}},
"ProtectedControls":["addon-disabled","movement-denied","position-hidden","contact-hidden","grants-restored","expired-generation","bad-second-command","bad-worker-reply","worker-interrupted","fresh-worker-control"]}
'@
$receiptBytes = $utf.GetBytes(($receiptJson -split '\r?\n') -join '')
$annotationBytes = $utf.GetBytes(($annotationJson -split '\r?\n') -join '')
if ((Get-PK39Sha256 $receiptBytes) -cne $receiptSha256 -or
    (Get-PK39Sha256 $annotationBytes) -cne $annotationSha256) {
    throw 'Frozen RP52 Full inputs differ.'
}
$receipt = $utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable
$annotated = $utf.GetString($annotationBytes) | ConvertFrom-Json -AsHashtable
$refs = $receipt.Scripts
$path = $receipt.ScratchDirectory
$scriptPins = [ordered]@{
    'A:1' = '5555FB3E97D49ABB2056F0A3E8245A065D075307C781BE114ED0835D64DE51E3'
    'B:1' = '6C5CB9B3105184DC86586B9B7AAA6244DD0103FC760A35A0171E236E23B2B07E'
    'B:2' = 'A79B6D6D3965BCAE0BFE8E2EB69B9F620C43EA1D60C1C03BAD2136F8EF9CC23E'
}
$inputs=@{ScenarioBytes=$scenarioBytes;PlannerBytes=$plannerBytes;InputBytes=$inputBytes;ExpectedBytes=$expectedBytes}
function Prepare([System.Collections.IDictionary]$Fact,$RawPlan,[string]$BadDigest) {
    $receiptRaw=$utf.GetBytes(($Fact|ConvertTo-Json -Depth 16 -Compress))
    $annotationRaw=$utf.GetBytes(($RawPlan|ConvertTo-Json -Depth 32 -Compress))
    $digest=if($BadDigest){$BadDigest}else{Get-PK39Sha256 $annotationRaw}
    New-PK39FullDisplayReview @inputs -ReviewReceiptBytes $receiptRaw -ReviewReceiptSha256 (Get-PK39Sha256 $receiptRaw) -AnnotationBytes $annotationRaw -AnnotationSha256 $digest
}
$spy={
    param($Launcher,$Receipt,$Plan,$Expected,$FullDisplayReview)
    if($Expected.Samples.Count -ne 25 -or @($Expected.Samples|ForEach-Object To).Count -ne 44){throw 'Inventory was displaced.'}
    Open-LiveFullDisplayReview $Launcher $Receipt $Plan $FullDisplayReview
}
function ReadProjection([hashtable]$Prepared) {
    $pin=$Prepared.FullDisplayReview.PlanSha256
    $readerArgs=@{
        Launcher=@{mode='Full';anchorTick=3000;anchorSourceTick=300;anchorLeadTicks=2700;materializedPlanSha256=$pin}
        Receipt=@{mode='Full';materializedPlanSha256=$pin}
    }
    Invoke-PK39FullAnnotation -Reader $spy -ReaderArguments $readerArgs -Prepared $Prepared
}
$reviewedInputs=$inputs.Clone()
$reviewedInputs.ReviewReceiptBytes=$receiptBytes
$reviewedInputs.ReviewReceiptSha256=$receiptSha256
$reviewedInputs.AnnotationBytes=$annotationBytes
$reviewedInputs.AnnotationSha256=$annotationSha256
$prepared=New-PK39FullDisplayReview @reviewedInputs
$original=$prepared.FullDisplayReview.OriginalPlan
foreach ($participant in $scriptPins.Keys) {
    $script=$original.Scripts[$participant]
    if ($script.Sha256 -cne $scriptPins[$participant] -or $script.Path -cne $refs[$participant].Path) {
        throw "Frozen Full script differs for $participant."
    }
}
if ($original.Contains('FullDisplay') -or $original.Steps.Count -ne 46 -or $original.AnchorTick -ne 3000 -or
    $original.Signals['position-hidden'].Tick -ne 4294 -or $prepared.AnchorSourceTick -ne 300 -or
    $prepared.AnchorLeadTicks -ne 2700 -or $prepared.Expected.Samples.Count -ne 25 -or
    @($prepared.Expected.Samples | ForEach-Object To).Count -ne 44 -or
    (Get-PK39Sha256 $prepared.FullDisplayReview.PlanBytes) -cne $annotationSha256) {
    throw 'Materialized inputs differ from the independent frozen Full expectations.'
}
$opened=ReadProjection $prepared
if(($opened.Schedule.Transitions.WakeOffset -join ',') -cne '1240,1320,1400'){throw 'Wrong synthetic wake schedule.'}
'PASS: typed synthetic Full reader with exact 25/44 and all three wakes.'
function MustRefuse([string]$Name,[string]$Pattern,[scriptblock]$Case){
    try{& $Case|Out-Null}catch{if($_.Exception.Message -notmatch $Pattern){throw};"PASS: $Name";return}
    throw "Expected refusal: $Name"
}
MustRefuse 'changed frozen annotation under original pin' 'reviewed annotation bytes' {
    $bad=$reviewedInputs.Clone()
    $bad.AnnotationBytes=[byte[]]$annotationBytes.Clone()
    $bad.AnnotationBytes[0]=32
    New-LiveFullDisplayReviewInput $bad
}
MustRefuse 'missing anchor' 'Full anchor' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.Remove('AnchorTick');Prepare $x $annotated}
MustRefuse 'wrong anchor' 'Full anchor' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.AnchorTick=3001;Prepare $x $annotated}
MustRefuse 'missing script' 'script membership' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.Scripts=[ordered]@{'A:1'=$refs['A:1'];'B:1'=$refs['B:1']};Prepare $x $annotated}
MustRefuse 'wrong script path' 'script reference' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.Scripts['A:1'].Path="$path\scenario-inputs\B.txt";Prepare $x $annotated}
MustRefuse 'wrong planner preimage' 'source preimage' {$x=($utf.GetString($receiptBytes) | ConvertFrom-Json -AsHashtable);$x.PlannerSha256='9'*64;Prepare $x $annotated}
MustRefuse 'changed scenario bytes' 'reviewed scenario bytes' {$inputs.ScenarioBytes=$utf.GetBytes('@{}');try{Prepare $receipt $annotated}finally{$inputs.ScenarioBytes=$scenarioBytes}}
MustRefuse 'wrong reviewed annotation digest' 'reviewed annotation bytes' {Prepare $receipt $annotated ('9'*64)}
MustRefuse 'displaced annotated checkpoint with matching raw digest' 'independently reconstructed plan differs' {
    $bad=($annotated|ConvertTo-Json -Depth 32|ConvertFrom-Json -AsHashtable)
    $bad.Signals['position-hidden'].Tick++
    ReadProjection (Prepare $receipt $bad)
}

$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile("$tools/wreckshop.ps1",[ref]$null,[ref]$errors)
if ($errors.Count) { throw 'Installed Full review caller does not parse' }
foreach($name in 'Assert-FullDisplayNormalizationRoute','ConvertTo-FullDisplayNormalizationReview') {
    $fn=$ast.Find({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$false)
    . ([scriptblock]::Create($fn.Extent.Text))
}

function New-ToySettingsEvidence {
    $header=@{kind='authorityCapture';schemaVersion=1;runId=9;sessionId=9;process=100}
    $request=@{schemaVersion=1;mode='Full';scenarioSha256=('A'*64);anchorLeadTicks=2700
        expected=@{run='9';session='9';host=100;viewer_b=72;anchor=3000;fences=@(4280,4360,4440);trigger_ticks=@(4240,4320,4400)}
        admission=@{sequence=4;tick=3750;player=72;peer=12;epoch=2};anchorSource=@{sequence=1;tick=300}}
    $event=@{kind='fullDisplaySettingsApplication';sequence=6;tick=3751;status='accepted'
        requestSha256=('B'*64);scenarioSha256=('A'*64);admissionSequence=4;anchorSourceSequence=1
        accepted=@{run='9';session='9';host=100;viewer_b=72;anchor=3000;fences=@(4280,4360,4440);trigger_ticks=@(4240,4320,4400)}}
    $native=@{kind='viewerDisplaySettings';sequence=6;tick=3751;result='accepted';admissionSequence=4;anchorSourceSequence=1
        sourceSha256=('b'*64);scenarioSha256=('a'*64);viewer=72;anchorTick=3000;bPeer=12;bEpoch=2
        triggerTicks=@(4240,4320,4400);fences=@(4280,4360,4440)}
    @{
        Application=@{Request=$request;RequestSha256=('B'*64);ScenarioSha256=('A'*64);AuthorityHeader=$header.Clone();Event=$event}
        Binding=@{
            Expected=@{run='9';session='9';host=100;viewer_b=72;anchor=3000;trigger_ticks=@(4240,4320,4400);fences=@(4280,4360,4440)}
            Admission=@{run='9';session='9';host=100;player=72;sequence=4;tick=3750}
            Audiences=@{B=@{Role='B';Player=72;Peer=12;Epoch=2;AdmissionSequence=4;AdmissionTick=3750;BaselineTick=3751;BaselinePublication=5}}
            Sources=@{BaseSequence=1;AnchorSourceTick=300;AnchorLeadTicks=2700}
        }
        Journal=@{Header=$header;Rows=@($native,@{kind='viewerDisplayScheduled';sequence=9;player=72;anchorTick=3000
            admissionSequence=4;stagedAfterTick=4240;targetTick=4241;step='hidePosition'})}
    }
}
$envelope=New-LiveFullDisplayReviewInput $reviewedInputs
if (($envelope.Keys -join '|') -cne 'PlanSha256|OriginalPlan|Expected|AnchorSourceTick|AnchorLeadTicks') {
    throw 'Full review JSON inventory differs.'
}
function Get-EnvelopeBytes($Envelope) { return ,$utf.GetBytes(($Envelope | ConvertTo-Json -Depth 32 -Compress)) }
$applicationFixture=New-ToySettingsEvidence
$outerEnvelope=@{Plan=$envelope;Application=$applicationFixture.Application}
$bytes=Get-EnvelopeBytes $outerEnvelope
$externalPin=Get-PK39Sha256 $bytes
$planBytes=$prepared.FullDisplayReview.PlanBytes
MustRefuse 'wrong independently supplied review digest' 'differs from the independent pin' {
    ConvertTo-FullDisplayNormalizationReview $bytes ('9'*64) $planBytes @{}
}
MustRefuse 'wrong independently supplied receipt digest' 'reviewed materialization receipt bytes' {
    $bad=$reviewedInputs.Clone()
    $bad.ReviewReceiptSha256='9'*64
    New-LiveFullDisplayReviewInput $bad
}
$plan=ConvertFrom-Json -InputObject ($utf.GetString($planBytes)) -AsHashtable
$launch=@{mode='Full';anchorTick=3000L;anchorSourceTick=300L;anchorLeadTicks=2700L;materializedPlanSha256=$envelope.PlanSha256}
$closed=@{mode='Full';materializedPlanSha256=$envelope.PlanSha256}
Assert-FullDisplayNormalizationRoute 'synthetic-envelope.json' $externalPin $launch $closed $plan
$opened=ConvertTo-FullDisplayNormalizationReview $bytes $externalPin $planBytes $launch
$review=$opened.FullDisplayReview
if ($opened.Expected.Samples.Count -ne 25 -or @($opened.Expected.Samples | ForEach-Object To).Count -ne 44 -or
    $review.OriginalPlan.Contains('FullDisplay') -or $review.OriginalPlan.Steps.Count -ne 46 -or
    (Get-PK39Sha256 $review.PlanBytes) -cne $envelope.PlanSha256 -or
    $review.OriginalPlan.AnchorTick -ne 3000 -or $review.OriginalPlan.Scripts.Count -ne 3) {
    throw 'Original PK39 inputs changed across the TI74 bridge.'
}
foreach ($key in 'A:1','B:1','B:2') {
    $reference=$receipt.Scripts[$key]
    $script=$review.OriginalPlan.Scripts[$key]
    if ($script.Path -cne $reference.Path -or $script.Sha256 -cne $reference.Sha256) {
        throw "Original script reference drift: $key"
    }
}
$result=Open-LiveFullDisplayReview $launch $closed $plan $review
if (($result.Schedule.Transitions.WakeOffset -join '/') -cne '1240/1320/1400' -or $result.PlanSha256 -cne $envelope.PlanSha256) {
    throw 'EV61 did not open the exact producer annotation.'
}
"PASS PK39 -> installed Full intake -> EV61; review=$externalPin plan=$($result.PlanSha256); 46 ordered steps; 25/44; A:1,B:1,B:2"
foreach($field in 'anchorTick','anchorSourceTick','anchorLeadTicks') {
    MustRefuse "wrong closed $field" 'Closed launcher anchor differs' {
        $foreign=$launch.Clone(); $foreign[$field]++
        ConvertTo-FullDisplayNormalizationReview $bytes $externalPin $planBytes $foreign
    }
}
MustRefuse 'missing explicit review' 'Missing independently reviewed closed Full' {
    Assert-FullDisplayNormalizationRoute '' '' $launch $closed $plan
}
MustRefuse 'missing fifth field' 'Expected independently reviewed Full plan' {
    $bad=([hashtable]$envelope).Clone(); $bad.Remove('AnchorLeadTicks')
    $mutated=Get-EnvelopeBytes @{Plan=$bad;Application=(New-ToySettingsEvidence).Application}
    ConvertTo-FullDisplayNormalizationReview $mutated (Get-PK39Sha256 $mutated) $planBytes $launch
}
MustRefuse 'extra PlanBytes field' 'Expected independently reviewed Full plan' {
    $bad=([hashtable]$envelope).Clone(); $bad.PlanBytes=$planBytes
    $mutated=Get-EnvelopeBytes @{Plan=$bad;Application=(New-ToySettingsEvidence).Application}
    ConvertTo-FullDisplayNormalizationReview $mutated (Get-PK39Sha256 $mutated) $planBytes $launch
}
MustRefuse 'closed annotation byte swap' 'Materialized Full plan bytes differ' {
    $newPlan=ConvertFrom-Json -InputObject ($utf.GetString($planBytes)) -AsHashtable
    $newPlan.FullDisplay.Requests[0].WakeTick++
    $annotation=Get-EnvelopeBytes $newPlan
    ConvertTo-FullDisplayNormalizationReview $bytes $externalPin $annotation $launch
}
MustRefuse 'repinned annotated wake swap' 'independently reconstructed plan differs' {
    $newPlan=ConvertFrom-Json -InputObject ($utf.GetString($planBytes)) -AsHashtable
    $newPlan.FullDisplay.Requests[0].WakeTick++
    $annotation=Get-EnvelopeBytes $newPlan
    $mutated=([hashtable]$envelope).Clone(); $mutated.PlanSha256=Get-PK39Sha256 $annotation
    $newEnvelope=Get-EnvelopeBytes @{Plan=$mutated;Application=(New-ToySettingsEvidence).Application}
    $fakeLaunch=$launch.Clone();$fakeClosed=$closed.Clone()
    $fakeLaunch.materializedPlanSha256=$mutated.PlanSha256;$fakeClosed.materializedPlanSha256=$mutated.PlanSha256
    $payload=ConvertTo-FullDisplayNormalizationReview $newEnvelope (Get-PK39Sha256 $newEnvelope) $annotation $fakeLaunch
    Open-LiveFullDisplayReview $fakeLaunch $fakeClosed $newPlan $payload.FullDisplayReview
}
foreach($mode in 'EarlyMovement','Protocol') {
    $null=Assert-FullDisplayNormalizationRoute '' '' @{mode=$mode} @{mode=$mode} $review.OriginalPlan
    MustRefuse "$mode explicit Full review" 'requires an ordinary annotated Full' {
        Assert-FullDisplayNormalizationRoute 'synthetic-envelope.json' $externalPin @{mode=$mode} @{mode=$mode} $plan
    }
}


. "$tools/live/session/viewer-display.ps1"
. "$tools/live/session/full-display-binding.ps1"
. "$tools/live/trace.ps1"
$traceAst=[Management.Automation.Language.Parser]::ParseFile("$tools/live/trace.ps1",[ref]$null,[ref]$null)
$authoritySwitch=$traceAst.Find({param($node)
    $node -is [Management.Automation.Language.SwitchStatementAst] -and
    $node.Extent.Text.Contains("throw 'Unknown authority observation kind'")
},$true)
$readAuthorityRow=[scriptblock]::Create($authoritySwitch.Extent.Text)

function Confirm-ToySettings($f) { Confirm-LiveFullDisplaySettingsEvidence @f }
if ((ConvertTo-LiveDisplayPlanCanonical $result.Application | ConvertTo-Json -Depth 20 -Compress) -cne
    (ConvertTo-LiveDisplayPlanCanonical $applicationFixture.Application | ConvertTo-Json -Depth 20 -Compress)) {
    throw 'Independently acquired Full Application did not cross the closed review intact.'
}
$bridgeSettings=Confirm-LiveFullDisplaySettingsEvidence $result.Application $applicationFixture.Binding $applicationFixture.Journal
if ($bridgeSettings.Native.sequence -ne 6 -or $bridgeSettings.Accepted.viewer_b -ne 72) {
    throw 'Closed review did not retain the original native accepted settings.'
}
'PASS: independent Full Plan and Application reach the existing native settings validator.'
MustRefuse 'previous flat plan only' 'Full Plan and Application components' {
    $flat=Get-EnvelopeBytes $envelope
    ConvertTo-FullDisplayNormalizationReview $flat (Get-PK39Sha256 $flat) $planBytes $launch
}
MustRefuse 'absent independent Application' 'Missing independently reviewed Full Application' {
    $bad=Get-EnvelopeBytes @{Plan=$envelope;Application=$null}
    ConvertTo-FullDisplayNormalizationReview $bad (Get-PK39Sha256 $bad) $planBytes $launch
}
MustRefuse 'unreviewed Application substitution' 'differs from the independent pin' {
    $foreign=New-ToySettingsEvidence; $foreign.Application.Event.tick++
    $bad=Get-EnvelopeBytes @{Plan=$envelope;Application=$foreign.Application}
    ConvertTo-FullDisplayNormalizationReview $bad $externalPin $planBytes $launch
}
MustRefuse 'exchanged native verdict despite fresh envelope pin' 'original Host capture' {
    $foreign=New-ToySettingsEvidence; $foreign.Application.AuthorityHeader.process++
    $bad=Get-EnvelopeBytes @{Plan=$envelope;Application=$foreign.Application}
    $typed=ConvertTo-FullDisplayNormalizationReview $bad (Get-PK39Sha256 $bad) $planBytes $launch
    $input=Open-LiveFullDisplayReview $launch $closed $plan $typed.FullDisplayReview
    Confirm-LiveFullDisplaySettingsEvidence $input.Application $applicationFixture.Binding $applicationFixture.Journal
}
$f=New-ToySettingsEvidence
$row=$f.Journal.Rows[0]
$openedDisplay=@{Application=$f.Application}
& $readAuthorityRow
$settings=Confirm-ToySettings $f
if (![object]::ReferenceEquals($settings.Native,$row) -or
    ![object]::ReferenceEquals($settings.Accepted,$f.Application.Event.accepted) -or $settings.Native.sequence -ne 6) {
    throw 'Expected retained native settings and independently acquired verdict.'
}
'PASS original Full settings and actual verdict before original schedule'
MustRefuse 'settings row outside Full' 'outside independently reviewed Full' {
    $openedDisplay=$null
    & $readAuthorityRow
}
$cases=[ordered]@{
    'missing independent settings'=@({$f.Application=$null},'Missing independently reviewed')
    'missing native settings'=@({$f.Journal.Rows=@($f.Journal.Rows[1])},'Missing or duplicate')
    'duplicate native settings'=@({$f.Journal.Rows+=@($f.Journal.Rows[0])},'Missing or duplicate')
    'refused native settings'=@({$f.Journal.Rows[0].result='refused'},'positive integer|refused or malformed')
    'refused acquired verdict'=@({$f.Application.Event.status='refused'},'not accepted')
    'foreign source digest'=@({$f.Journal.Rows[0].sourceSha256='E'*64},'independently reviewed verdict')
    'foreign scenario digest'=@({$f.Journal.Rows[0].scenarioSha256='E'*64},'independently reviewed verdict')
    'foreign original Host'=@({$f.Application.AuthorityHeader.process=101},'original Host capture')
    'foreign captured Host'=@({$f.Journal.Header.process=101},'original Host capture')
    'native settings for A'=@({$f.Journal.Rows[0].viewer=71},'independently reviewed verdict')
    'native settings for another B epoch'=@({$f.Journal.Rows[0].bEpoch=3},'independently reviewed verdict')
    'native settings for another B peer'=@({$f.Journal.Rows[0].bPeer=13},'independently reviewed verdict')
    'changed original B admission'=@({$f.Journal.Rows[0].admissionSequence=5},'independently reviewed verdict')
    'changed original anchor source'=@({$f.Journal.Rows[0].anchorSourceSequence=2},'independently reviewed verdict')
    'changed native anchor'=@({$f.Journal.Rows[0].anchorTick++},'independently reviewed verdict')
    'changed native wake'=@({$f.Journal.Rows[0].triggerTicks[0]++},'independently reviewed verdict')
    'changed native fence'=@({$f.Journal.Rows[0].fences[0]++},'independently reviewed verdict')
    'string native fence'=@({$f.Journal.Rows[0].fences[0]='4280'},'display settings fences')
    'forged acquired tick'=@({$f.Application.Event.tick++},'independently reviewed verdict')
    'approval after first wake'=@({$f.Journal.Rows[0].tick=4240;$f.Application.Event.tick=4240},'wake window')
    'approval before B baseline'=@({$f.Binding.Audiences.B.BaselinePublication=7},'after original B baseline')
    'schedule before approval'=@({$f.Journal.Rows[1].sequence=5},'precede scheduling')
    'changed original lead'=@({$f.Binding.Sources.AnchorLeadTicks=2701},'2700-tick anchor lead')
    'changed separately reviewed request'=@({$f.Application.Request.admission.epoch=3},'original B and anchor sources')
}
foreach($case in $cases.GetEnumerator()){
    $f=New-ToySettingsEvidence
    & $case.Value[0]
    MustRefuse $case.Key $case.Value[1] {Confirm-ToySettings $f}
}


function New-ToyFullSession {
    $f = New-ToySettingsEvidence
    $hostRecord=@{role='Host';identity=100L;stop='Clean';exit=0;exitedAt='synthetic-complete'}
    $selection=@{Mode='Full';ScenarioSha256=('A'*64);Run=9L;Session=9L;HostProcess=100L}
    $native=$f.Journal.Rows[0]; $scheduled=$f.Journal.Rows[1]
    $f.Journal.Rows=@(for($i=1;$i -le 9;$i++){
        if($i -eq 6){$native}elseif($i -eq 9){$scheduled}else{@{kind='laneCommit';sequence=$i}}
    })
    $footer=@{kind='end';complete=$true;stopComplete=$true;incompleteTicks=0;workerTelemetryDrops=0
        attempted=9;written=9;droppedRecords=0}
    $script:closedToy=@{AuthorityHeader=$f.Application.AuthorityHeader;Event=$f.Application.Event;Journal=$f.Journal;Footer=$footer}
    $script:closedCalls=0
    $script:submitCalls=0
    $script:toyTicks = [Collections.Generic.Queue[long]]::new()
    $script:toyTicks.Enqueue(3751L)
    $script:toyTicks.Enqueue(3752L)
    $handoff=@{Selection=$selection;Submit={
        param($Selected,$Request)
        if($Selected.HostProcess -ne 100 -or $Request.expected.viewer_b -ne 72){throw 'Original request changed'}
        $script:submitCalls++
        $Request.expected.viewer_b=999
        $Selected.HostProcess=999
        @{RequestSha256=('B'*64);ReadClosed={$script:closedCalls++;$script:closedToy}}
    }}
    $ctx=@{mode='Full';identity=9L;active=@{};children=@();phases=@();FullDisplayBinding=$f.Binding}
    $ctx.FullDisplaySelection=Confirm-LiveFullDisplayStartup $ctx $handoff ('A'*64)
    $ctx.children=@(@{record=$hostRecord})
    $ctx.active=@{Host=@{record=$hostRecord};B=@{record=@{identity=102L}}}
    $ctx.phases=@(@{signal='b-first-join';attempt=1})
    $f.Binding.Audiences.B.Process=102L
    $ctx.FullDisplayRequest=New-LiveFullDisplayApplicationRequest $f.Binding ('A'*64)
    @{Context=$ctx;Owner=$handoff;Host=$hostRecord}
}
# The real watchdog and Host reader are not called. All observations are inert.
function Assert-LiveTime($Context) {}
function Get-LiveHostTick($Context) { $script:toyTicks.Dequeue() }
function Submit-ToyFull($fixture) {
    $ctx=$fixture.Context
    $ctx.FullDisplaySubmission=Submit-LiveFullDisplaySessionRequest $ctx $ctx.FullDisplayBinding $fixture.Owner.Submit
}
$f=New-ToyFullSession
Submit-ToyFull $f
if($submitCalls -ne 1 -or $closedCalls -ne 0 -or $f.Context.FullDisplayRequest.expected.viewer_b -ne 72 -or
    $f.Context.FullDisplaySelection.HostProcess -ne 100){throw 'Submission waited for or altered original evidence'}
MustRefuse 'Full result is not read while Host active' 'original closed Host' {Confirm-LiveFullDisplaySessionClosure $f.Context}
if($closedCalls){throw 'Closed reader was invoked before the original Host drained'}
$f.Context.active.Clear()
$result=Confirm-LiveFullDisplaySessionClosure $f.Context
if($closedCalls -ne 1 -or ![object]::ReferenceEquals($result.Event,$closedToy.Event) -or $result.Event.tick -ne 3751){
    throw 'Closure failed to retain the original native result'
}
'PASS Full submission before wake and authentic result after closure'
MustRefuse 'closed application cannot be read twice' 'closure was already checked' {Confirm-LiveFullDisplaySessionClosure $f.Context}
if($closedCalls -ne 1){throw 'Duplicate closed review touched the data owner'}

$f=New-ToyFullSession
MustRefuse 'explicit startup in non-Full mode' 'reviewed ordinary Full startup handoff' {
    Confirm-LiveFullDisplayStartup @{mode='GameplayZero';identity=9L;children=@()} $f.Owner ('A'*64)
}
$f.Owner.Selection.ScenarioSha256='E'*64
MustRefuse 'startup selection differs from reviewed scenario' 'reviewed ordinary Full startup handoff' {
    Confirm-LiveFullDisplayStartup @{mode='Full';identity=9L;children=@()} $f.Owner ('A'*64)
}
$f=New-ToyFullSession
$f.Context.active.B.record.identity=103L
MustRefuse 'request cannot use replacement B' 'original B readiness' {Submit-ToyFull $f}
$f=New-ToyFullSession
$toyTicks.Clear();$toyTicks.Enqueue(4240L)
MustRefuse 'request cannot be submitted at first wake' 'original wake window' {Submit-ToyFull $f}
if($submitCalls -or $closedCalls){throw 'Expired submission touched its data owner'}
$f=New-ToyFullSession
$toyTicks.Clear();$toyTicks.Enqueue(4239L);$toyTicks.Enqueue(4240L)
MustRefuse 'submission return at wake refuses' 'original wake window' {Submit-ToyFull $f}
MustRefuse 'submitted request cannot be retried' 'original B readiness' {Submit-ToyFull $f}

foreach($case in @(
    @{Name='missing late result'; Change={$script:closedToy=$null};Expected='unavailable after Host closure'}
    @{Name='incomplete authority footer'; Change={$script:closedToy.Footer.stopComplete=$false};Expected='complete Full display authority footer'}
    @{Name='native refusal at closure'; Change={$script:closedToy.Event.status='refused'};Expected='not accepted'}
    @{Name='native application at wake'; Change={$script:closedToy.Event.tick=4240;$script:closedToy.Journal.Rows[5].tick=4240};Expected='wake window'}
    @{Name='early native application'; Change={$script:closedToy.Event.tick=3750;$script:closedToy.Journal.Rows[5].tick=3750};Expected='after original B baseline|predates'}
    @{Name='native row missing from closed journal'; Change={$script:closedToy.Journal.Rows[5].kind='laneCommit'};Expected='Missing or duplicate'}
    @{Name='late result for another Host'; Change={$script:closedToy.AuthorityHeader.process=101};Expected='original Host capture'}
)){
    $f=New-ToyFullSession
    Submit-ToyFull $f
    $f.Context.active.Clear()
    & $case.Change
    MustRefuse $case.Name $case.Expected {Confirm-LiveFullDisplaySessionClosure $f.Context}
}
