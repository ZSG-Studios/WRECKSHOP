# The four source inputs are the actual installed public files.
$utf=[Text.UTF8Encoding]::new($false,$true)
$scenarioBytes=[IO.File]::ReadAllBytes((Join-Path $tools 'live/scenarios/first-playable.psd1'))
$plannerBytes=[IO.File]::ReadAllBytes((Join-Path $tools 'live/scenarios/plan.ps1'))
$inputBytes=[IO.File]::ReadAllBytes((Join-Path $tools 'live/scenarios/input.ps1'))
$expectedBytes=[IO.File]::ReadAllBytes((Join-Path $tools 'tests/multiplayer/expected.psd1'))
# RP52 receipt 91D608F7 used planner F57B45E5. Only the planner pin changes here.
# Keep the original annotation and concatenate the UTF-8 lines without separators.
$receiptSha256 = '5F2681C84CB11C9A911F896CF7C1F5B2E7A0FDB465A50773BC580D163E5B2540'
$annotationSha256 = '3D04B24333390B66EA4307EA8DEAD838659A649FC1BDE6C4BD34B707E18D1D2F'
$receiptJson = @'
{"Schema":1,"Mode":"Full","AnchorTick":3000,"AnchorSourceTick":300,"AnchorLeadTicks":2700,
"ScratchDirectory":"D:\\Synthetic\\WRECKSHOP\\.data\\testing\\experiences\\movement\\multiplayer\\2026-12-29_00-00-00-synthetic",
"ScenarioSha256":"71925F8791A25B3FFA221246EC30FD965DDEBFB7650C060CAA31BABE9C72CCC7",
"PlannerSha256":"B4C80F6B380601F0E4BFE2BDC5174B362FF1548392D58CC971BFC3595F3F491E",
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
$sourceInputs=@{ScenarioBytes=$scenarioBytes;PlannerBytes=$plannerBytes;InputBytes=$inputBytes;ExpectedBytes=$expectedBytes}
function Prepare([System.Collections.IDictionary]$Fact,$RawPlan,[string]$BadDigest) {
    $receiptRaw=$utf.GetBytes(($Fact|ConvertTo-Json -Depth 16 -Compress))
    $annotationRaw=$utf.GetBytes(($RawPlan|ConvertTo-Json -Depth 32 -Compress))
    $digest=if($BadDigest){$BadDigest}else{Get-PK39Sha256 $annotationRaw}
    New-PK39FullDisplayReview @sourceInputs -ReviewReceiptBytes $receiptRaw -ReviewReceiptSha256 (Get-PK39Sha256 $receiptRaw) -AnnotationBytes $annotationRaw -AnnotationSha256 $digest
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
$reviewedInputs=$sourceInputs.Clone()
$reviewedInputs.ReviewReceiptBytes=$receiptBytes
$reviewedInputs.ReviewReceiptSha256=$receiptSha256
$reviewedInputs.AnnotationBytes=$annotationBytes
$reviewedInputs.AnnotationSha256=$annotationSha256
$prepared=New-PK39FullDisplayReview @reviewedInputs
$original=$prepared.FullDisplayReview.OriginalPlan
