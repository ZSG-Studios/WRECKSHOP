#Requires -Version 7.2
$ErrorActionPreference = 'Stop'

$root = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
. "$root/tools/live/scenarios/rejoin.ps1"
. "$root/tools/live/session/native-before-expiry.ps1"
$registry = Import-PowerShellDataFile -LiteralPath "$root/tools/live/scenarios/rejoin-variants.psd1"
if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    . "$PSScriptRoot/fixture-slot.ps1"
    $scratch = Get-FixtureScratch 'test-live-fixtures' 'rejoin'
} else {
    $scratch = Join-Path $root ".data/testing/s1-rp4-$([guid]::NewGuid().ToString('N'))"
}
[void][IO.Directory]::CreateDirectory($scratch)
function Assert-Refused([string]$Message,[scriptblock]$Action) {
    try { $null = & $Action }
    catch {
        if ($_.Exception.Message -cne $Message) { throw }
        return
    }
    throw "Expected rejection: $Message"
}
function New-FakeRejoinEvidence([string]$ProofId) {
    $overlap = $ProofId -ceq 'concurrent-same-player'
    $retirementBits='4024000000000000'
    $admissionBits=if ($overlap) {$retirementBits} else {'4025000000000000'}
    @{
        ProofId=$ProofId; RunId='offline-fixture'; SessionId=77; HostProcess=80; AnchorTick=3000; DroppedRecords=0
        NativeExpiry=@{
            Binding=@{Run=77;Session=77;Host=80;ClockInstance=9;ClockEpoch=3
                OldProcess=81;NewProcess=82;OldPeer=501;NewPeer=502;OldEpoch=21;NewEpoch=22;Player=40}
            Claim=@{Schema=2;Domain='native-binary64-seconds';OriginalRef=1;RetirementRef=2;AdmissionRef=3
                DeadlineBits='4026000000000000';RetirementBits=$retirementBits;AdmissionBits=$admissionBits}
            Journal=@{
                Header=@{kind='authorityCapture';schemaVersion=1;runId=77;sessionId=77;process=80}
                Rows=@(
                    @{kind='admittedPeer';sequence=1;tick=3001;peer=501;epoch=21;player=40;clockInstance=9;clockEpoch=3}
                    @{kind='retiredPeer';sequence=2;tick=3199;peer=501;epoch=21;player=40;reason='replacement'
                        elapsedNs=2000000000L
                        nativeSnapshot=@{kind='in-force-at-retirement';timerState='active';deadlineBits='4026000000000000'
                            clockInstance=9;clockEpoch=3}
                        nativePoint=@{kind='event-point';bits=$retirementBits;clockInstance=9;clockEpoch=3}}
                    @{kind='admittedPeer';sequence=3;tick=3200;peer=502;epoch=22;player=40;elapsedNs=2100000000L
                        nativePoint=@{kind='event-point';bits=$admissionBits;clockInstance=9;clockEpoch=3;retirementRef=2}}
                    @{kind='hostStop';sequence=4;tick=3254;appExitCode=0}
                )
                Footer=@{kind='end';attempted=4;written=4;droppedRecords=0;incompleteTicks=0
                    workerTelemetryDrops=0;lastTick=3254;complete=$true;stopComplete=$true}
            }
        }
        Lifecycle=@{
            OriginalProcess=81; ReplacementProcess=82
            OriginalStartOrder=1; OriginalExitOrder=if ($overlap) { 4 } else { 2 }
            ReplacementStartOrder=if ($overlap) { 2 } else { 3 }
            ReplacementAttemptOrder=if ($overlap) { 3 } else { 4 }
            OriginalExitKind=if ($overlap) { 'Clean' } else { 'Crash' }
        }
        Host=@{
            Original=@{
                HostProcess=80; Process=81; Player=40; Generation=8; Peer=501; Epoch=21; AdmissionSequence=1; Body='lane'
                OwnerGeneration=8; Tick=3094; Xmm=100; Hits=1
            }
            Retirement=@{HostProcess=80; Sequence=2; ElapsedNs=2000000000L; Generation=8; Reason='replaced'}
            Replacement=@{
                HostProcess=80; Sequence=3; ElapsedNs=2100000000L
                Process=82; Player=40; Generation=9; Peer=502; Epoch=22
            }
            Baseline=@{
                HostProcess=80; Process=82; Sequence=4; Generation=9; Body='lane'
                Tick=3200; RecipientTick=3200; Xmm=100; RecipientXmm=100; Hits=1; RecipientHits=1
                Revision=22; RecipientRevision=22; CueIds=@(); RecipientFirstBaseline=$true
                OwnerGeneration=$null; RecipientOwnerGeneration=$null
            }
        }
        Motion=@{
            HostProcess=80; Body='lane'; RecipientProcess=82; RecipientTick=3254; RecipientGeneration=9
            ObservedTicks=@(3200..3254); CueIds=@(); PeakControllingGenerations=1; FinalXmm=110; RecipientXmm=110
            FinalHits=1; RecipientHits=1; FinalOwnerGeneration=9; RecipientOwnerGeneration=9
            FinalRevision=24; RecipientRevision=24; MotionEffects=@(@{Generation=9; Tick=3240; DeltaXmm=10; RequestId=66})
        }
    }
}
$cases = @(
    @{Proof='crash-rejoin-inside-timeout'; Expected='Missing replacement retirement before timeout'; Change={
        param($e)
        $e.NativeExpiry.Claim.AdmissionBits = $e.NativeExpiry.Claim.DeadlineBits
        $e.NativeExpiry.Journal.Rows[2].nativePoint.bits = $e.NativeExpiry.Claim.DeadlineBits
    }}
    @{Proof='crash-rejoin-inside-timeout'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.Reason = 'timeout'
    }}
    @{Proof='crash-rejoin-inside-timeout'; Expected='Replacement did not follow the observed crash exit'; Change={
        param($e) $e.Lifecycle.OriginalExitKind = 'Clean'
    }}
    @{Proof='concurrent-same-player'; Expected='No observed live-process overlap'; Change={
        param($e) $e.Lifecycle.OriginalExitOrder = 2; $e.Lifecycle.ReplacementStartOrder = 3
    }}
    @{Proof='concurrent-same-player'; Expected='No observed live-process overlap'; Change={
        param($e) $e.Lifecycle.ReplacementAttemptOrder = 5
    }}
    @{Proof='concurrent-same-player'; Expected='Missing distinct observed process order'; Change={
        param($e) $e.Lifecycle.ReplacementProcess = $e.Lifecycle.OriginalProcess
    }}
    @{Proof='concurrent-same-player'; Expected='Original holding state or replacement generation differs'; Change={
        param($e) $e.Host.Replacement.Player = 41
    }}
    @{Proof='concurrent-same-player'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.HostProcess = 84
    }}
    @{Proof='concurrent-same-player'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.Sequence = 34
    }}
    @{Proof='concurrent-same-player'; Expected='Replacement baseline disagrees or replayed a cue'; Change={
        param($e) $e.Host.Baseline.CueIds = @(44)
    }}
    @{Proof='concurrent-same-player'; Expected='Replacement baseline disagrees or replayed a cue'; Change={
        param($e) $e.Host.Baseline.RecipientOwnerGeneration = 8
    }}
    @{Proof='concurrent-same-player'; Expected='Missing complete single-effect motion evidence'; Change={
        param($e) $e.Motion.ObservedTicks = @(3201..3254)
    }}
    @{Proof='concurrent-same-player'; Expected='Missing complete single-effect motion evidence'; Change={
        param($e) $e.Motion.MotionEffects += @{Generation=8;Tick=3240;DeltaXmm=-10;RequestId=67}
    }}
    @{Proof='concurrent-same-player'; Expected='Wrong generation or movement request settled'; Change={
        param($e) $e.Motion.MotionEffects[0].Generation = 8
    }}
)
foreach ($case in $cases) {
    $evidence = New-FakeRejoinEvidence $case.Proof
    & $case.Change $evidence
    Assert-Refused $case.Expected { Assert-LiveRejoinEvidence $registry $case.Proof $evidence }
}

$nativeCases = @(
    @{Expected='Unsupported exact snapshot schema or domain'; Change={param($e) $e.NativeExpiry.Claim.Schema=1}}
    @{Expected='Native expiry evidence differs from the observed rejoin binding'; Change={param($e) $e.NativeExpiry.Binding.NewProcess=99}}
    @{Expected='Native expiry evidence differs from the observed rejoin binding'; Change={param($e) $e.NativeExpiry.Claim.RetirementRef=1}}
    @{Expected='Missing replacement retirement before timeout'; Change={param($e) $e.NativeExpiry.Journal.Rows[1].Remove('nativePoint')}}
    @{Expected='Claim substitutes exact bits under a journal reference'; Change={param($e) $e.NativeExpiry.Claim.DeadlineBits='4027000000000000'}}
    @{Expected='Native clock is absent or differs across observations'; Change={param($e) $e.NativeExpiry.Journal.Rows[2].nativePoint.clockEpoch=4}}
    @{Expected='Native expiry events differ from the observed rejoin timing'; Change={param($e) $e.NativeExpiry.Journal.Rows[2].tick=3201}}
    @{Expected='Missing replacement retirement before timeout'; Change={
        param($e)
        $e.NativeExpiry.Claim.RetirementBits=$e.NativeExpiry.Claim.DeadlineBits
        $e.NativeExpiry.Claim.AdmissionBits=$e.NativeExpiry.Claim.DeadlineBits
        $e.NativeExpiry.Journal.Rows[1].nativePoint.bits=$e.NativeExpiry.Claim.DeadlineBits
        $e.NativeExpiry.Journal.Rows[2].nativePoint.bits=$e.NativeExpiry.Claim.DeadlineBits
    }}
)
foreach ($case in $nativeCases) {
    $evidence = New-FakeRejoinEvidence 'concurrent-same-player'
    $null = & $case.Change $evidence
    Assert-Refused $case.Expected { Assert-LiveRejoinEvidence $registry $evidence.ProofId $evidence }
}

foreach ($proof in 'crash-rejoin-inside-timeout','concurrent-same-player') {
    $plan = New-LiveRejoinPlan -Registry $registry -ProofId $proof -AnchorTick 3000 -ScratchDirectory $scratch
    $trace = [Collections.Generic.List[string]]::new()
    $context = @{Trace=$trace}
    $lifecycle = @{
        Start={param($context,$step) $context.Trace.Add("Start $($step.Role)")}
        Wait={
            param($context,$step)
            $context.Trace.Add($step.Signal)
            @{Signal=$step.Signal; EvidenceId='synthetic'; State='Exited'}
        }
        Stop={param($context,$step) $context.Trace.Add("Stop $($step.Role) $($step.Mode)")}
    }
    Invoke-LiveRejoinPlan -Plan $plan -Context $context -Lifecycle $lifecycle
    if ($proof -ceq 'crash-rejoin-inside-timeout') {
        $barrier = 'observed-crash-exit'
        if ($trace.IndexOf('Stop BOriginal Crash') -ge $trace.IndexOf($barrier) -or !$trace.Contains('Stop BOriginal Crash')) {
            throw 'Crash did not precede the replacement barrier'
        }
    } else {
        $barrier = 'observed-original-still-live'
        if ($trace.Contains('Stop BOriginal Clean') -or !$trace.Contains('original-stop-state')) {
            throw 'Already exited original was stopped again'
        }
    }
    if (!$trace.Contains($barrier) -or $trace.IndexOf($barrier) -ge $trace.IndexOf('Start BReplacement')) {
        throw 'Replacement bypassed the observed barrier'
    }
    $proofResult = Assert-LiveRejoinEvidence $registry $proof (New-FakeRejoinEvidence $proof)
    if ($proofResult.MotionTick -ne 3240) { throw 'Wrong qualified proof fixture' }
    $lifecycle.Wait = {param($context,$step) @{Signal=$step.Signal}}
    Assert-Refused 'Missing observed rejoin barrier: host-ready' { Invoke-LiveRejoinPlan $plan $context $lifecycle }
}

"Passed two rejoin plans and $($cases.Count + $nativeCases.Count) disproof fixtures. Inputs: $scratch"

. "$root/tools/live/scenarios/rejoin-receipt.ps1"

function Write-RejoinReceiptFixtureJson($Path,$Data) {
    $Data | ConvertTo-Json -Depth 24 -WarningAction Stop | Set-Content -LiteralPath $Path
    (Get-FileHash -LiteralPath $Path).Hash
}

function New-RejoinReceiptFixture([string]$Proof,[string]$Name,[string]$Fault) {
    $folder=Join-Path $scratch "receipts/$Name"
    New-Item -ItemType Directory -Path $folder -ErrorAction Stop | Out-Null
    $paths=@{Result="$folder/result.json";Launcher="$folder/launcher.json";Collection="$folder/rejoin-collection.json"
        Journal="$folder/authority.jsonl";Evidence="$folder/observed.json";MaterializedPlan="$folder/materialized-plan.json"
        Registry="$root/tools/live/scenarios/rejoin-variants.psd1"}
    $e=New-FakeRejoinEvidence $Proof
    $native=$e.NativeExpiry
    $journal=$native.Journal
    $native.Remove('Journal')
    $e.Remove('NativeExpiry')
    $registrySha=(Get-FileHash -LiteralPath $paths.Registry).Hash
    $planSha=Write-RejoinReceiptFixtureJson $paths.MaterializedPlan @{proofId=$Proof}
    @($journal.Header)+$journal.Rows+@($journal.Footer) | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 12 } | Set-Content -LiteralPath $paths.Journal
    $journalSha=(Get-FileHash -LiteralPath $paths.Journal).Hash
    $native.JournalSha256=$journalSha
    $e.AuthorityJournalSha256=$journalSha
    $life=$e.Lifecycle.Clone()
    if ($Fault -eq 'wrong-owner') { $e.Motion.RecipientOwnerGeneration=999 }
    if ($Fault -eq 'replayed-cue') { $e.Host.Baseline.CueIds=@('previous-cue') }
    if ($Fault -eq 'wrong-run') { $e.RunId='different-run' }
    $collection=@{SchemaVersion=1;ProofId=$Proof;RunId='offline-fixture';HostProcess=80;AnchorTick=3000
        RegistrySha256=$registrySha;MaterializedPlan='materialized-plan.json';MaterializedPlanSha256=$planSha
        CollectionComplete=($Fault -ne 'incomplete');NativeStatus='before';NativeExpiry=$native;Lifecycle=$life}
    $collectionSha=Write-RejoinReceiptFixtureJson $paths.Collection $collection
    $launcher=@{schemaVersion=1;mode='RejoinVariant';scope='windows-live-rejoin-variant';variant=$Proof
        runId='offline-fixture';sessionId=77;subject='synthetic';anchorTick=3000
        variantCollection='rejoin-collection.json';variantCollectionSha256=$collectionSha;variantRegistrySha256=$registrySha
        materializedPlan='materialized-plan.json';materializedPlanSha256=$planSha
        roleIdentities=@{Host=80;B=81;BClean=82}}
    $launcherSha=Write-RejoinReceiptFixtureJson $paths.Launcher $launcher
    $result=@{result='pass';exitCode=0;mode='RejoinVariant';evidenceLayer='rejoin-variant-collection'
        coverage=$Proof;run='offline-fixture';subject='synthetic';sessionId=77;skipped=@()
        launcher='launcher.json';launcherSha256=$launcherSha;variantCollection='rejoin-collection.json'
        variantCollectionSha256=$collectionSha;variantRegistrySha256=$registrySha
        materializedPlan='materialized-plan.json';materializedPlanSha256=$planSha}
    $reviewed=@{ResultSha256=(Write-RejoinReceiptFixtureJson $paths.Result $result);EvidenceSha256=(Write-RejoinReceiptFixtureJson $paths.Evidence $e)
        RegistrySha256=$registrySha;JournalSha256=$journalSha}
    if ($Fault -eq 'tampered-journal') { Add-Content -LiteralPath $paths.Journal -Value ' ' }
    if ($Fault -eq 'wrong-receipt-journal') {
        Add-Content -LiteralPath $paths.Journal -Value ' '
        $reviewed.JournalSha256=(Get-FileHash -LiteralPath $paths.Journal).Hash
    }
    @{Paths=$paths;Reviewed=$reviewed}
}

$receiptCrash='crash-rejoin-inside-timeout'
$receiptConcurrent='concurrent-same-player'
$receiptCases=@(
    @{Id='complete-crash';Proof=$receiptCrash}
    @{Id='complete-concurrent';Proof=$receiptConcurrent}
    @{Id='incomplete-collection';Proof=$receiptCrash;Fault='incomplete';Reason='Collection differs from the completed variant binding'}
    @{Id='changed-terminal-bytes';Proof=$receiptConcurrent;Fault='tampered-journal';Reason='terminal journal bytes differ from the reviewed digest'}
    @{Id='wrong-collection-journal-pin';Proof=$receiptCrash;Fault='wrong-receipt-journal';Reason='Terminal journal differs from the collection digest'}
    @{Id='wrong-normalized-run';Proof=$receiptConcurrent;Fault='wrong-run';Reason='Independent observations differ from the completed variant binding'}
    @{Id='replayed-cue';Proof=$receiptCrash;Fault='replayed-cue';Reason='Replacement baseline disagrees or replayed a cue'}
    @{Id='wrong-recipient-owner';Proof=$receiptConcurrent;Fault='wrong-owner';Reason='Missing complete single-effect motion evidence'}
)
foreach ($case in $receiptCases) {
    $s=New-RejoinReceiptFixture $case.Proof $case.Id $case.Fault
    $errorText=$null
    $out=$null
    try { $out=Assert-LiveRejoinReceipt -ProofId $case.Proof -Paths $s.Paths -Reviewed $s.Reviewed }
    catch { $errorText=$_.Exception.Message }
    if ($case.Reason) {
        if ($errorText -cne $case.Reason) { throw "$($case.Id) unexpected refusal '$errorText'" }
    } elseif ($errorText -or $out.Result -cne 'pass' -or $out.EvidenceLayer -cne 'independent-rejoin-comparison') {
        throw "$($case.Id) unexpected outcome '$errorText'"
    }
    "PASS rejoin receipt $($case.Id)"
}
"Passed 2 rejoin receipt positives and 6 refusal fixtures."
