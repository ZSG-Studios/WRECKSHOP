#Requires -Version 7.2

function Get-LiveSupplementalGameplayAuthorRows([long] $Anchor, [long] $Segment) {
    $setup = @{ SchemaVersion=1; TickRateHz=60; InputLeadTicks=6; Scripts=@{'A:1'=@(@{Tick=30;Action='take'})} }
    Get-LiveScenarioInput $setup 'A:1' $Anchor
    $culture = [Globalization.CultureInfo]::InvariantCulture
    for ($index=0; $index -lt 5; $index++) {
        $target = Get-LiveScenarioTick $Segment (12 + $index)
        $eligible = $target - 16
        '{0} {1} right' -f $eligible.ToString($culture),$target.ToString($culture)
    }
}

function New-LiveSupplementalGameplayPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable] $Plan,
        [Parameter(Mandatory)][string] $Mode,
        [Parameter(Mandatory)][Collections.IDictionary] $AnchorObservation,
        [Parameter(Mandatory)][Collections.IDictionary] $TrialPins
    )

    $leg = switch -CaseSensitive ($Mode) {
        'GameplayZero' { 'zero' }
        'GameplayImpaired' { 'impaired' }
        default { throw 'Select one exact supplemental gameplay mode' }
    }
    if ($TrialPins.Mode -cne $Mode -or $TrialPins.Feature -cne 'gameplay-trial' -or
        ($TrialPins.ProjectSchema -isnot [int] -and $TrialPins.ProjectSchema -isnot [long]) -or
        $TrialPins.ProjectSchema -ne 3 -or
        ($TrialPins.FinalOffset -isnot [int] -and $TrialPins.FinalOffset -isnot [long]) -or
        $TrialPins.FinalOffset -ne 57 -or
        $TrialPins.SupplementalGameplayProfileSha256 -cnotmatch '\A[0-9A-F]{64}\z') {
        throw 'Require the reviewed same-mode development schema 3 profile at final offset 57'
    }
    if ($Plan.SchemaVersion -ne 1 -or $Plan.Experience -cne 'movement' -or
        $Plan.Subject -cne 'experiences/movement/multiplayer' -or $Plan.BeforeB -cne 'a-exit' -or
        $Plan.Signals['host-ready'].Kind -cne 'HostReady' -or $Plan.Signals['host-ready'].SourceRole -cne 'Host' -or
        $Plan.Commit -cnotmatch '\A[0-9a-f]{40}\z' -or $Plan.ProtocolSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $Plan.ArtifactSha256 -isnot [Collections.IDictionary]) { throw 'Require the pinned first-playable plan shape' }
    $artifacts = [ordered]@{}
    foreach ($role in 'client','server','worker','module') {
        if ($Plan.ArtifactSha256[$role] -cnotmatch '\A[0-9A-F]{64}\z') { throw "Missing reviewed $role artifact pin" }
        $artifacts[$role] = $Plan.ArtifactSha256[$role]
    }

    $source = [ordered]@{}
    foreach ($key in 'Run','Session','HostProcess','WorkerProcess','Tick','SourceSequence') {
        $value = $AnchorObservation[$key]
        if (($value -isnot [int] -and $value -isnot [long]) -or $value -lt 1) {
            throw "Missing observed Host anchor coordinate: $key"
        }
        $source[$key] = $value
    }
    if ($source.HostProcess -eq $source.WorkerProcess -or
        ($Plan.AnchorTick -isnot [int] -and $Plan.AnchorTick -isnot [long]) -or
        $Plan.AnchorTick -le $source.Tick -or
        $Plan.AnchorTick - $source.Tick -lt [Math]::Max(300, [int]$Plan.MinimumAnchorLeadTicks)) {
        throw 'Invalid observed Host anchor or ordinary lead'
    }
    $anchor = $Plan.AnchorTick
    $segment = Get-LiveScenarioTick $anchor 812
    $final = Get-LiveScenarioTick $anchor 869

    $vectorPath = Join-Path $PSScriptRoot '../../tests/multiplayer/supplemental-gameplay-vectors.psd1'
    $vectorSha256 = 'C8429BD4440A6CFEFAEA8C85041509CEC97A7ACC1775480D76ED784830122E90'
    if ((Get-FileHash -LiteralPath $vectorPath -ErrorAction Stop).Hash -cne $vectorSha256) {
        throw 'Supplemental gameplay author vectors differ from the reviewed bytes'
    }
    $oracle = Import-PowerShellDataFile -LiteralPath $vectorPath
    $vector = $oracle.Legs[$leg]
    $offers = foreach ($slot in $oracle.Offers) {
        $sourceTick = Get-LiveScenarioTick $segment $slot.Source
        $target = Get-LiveScenarioTick $segment $slot.Target
        $eligible = $target - 16
        @{
            Id=$slot.Id; SequenceOffset=$slot.SequenceOffset; Action='right'
            QASourceTick=$sourceTick; EligibleTick=$eligible; LastOfferConfirmedTick=$sourceTick; TargetTick=$target
        }
    }
    $windows = foreach ($entry in $vector.Intake) {
        $offset,$id,$copy = $entry.Split(' ')
        $offer = $offers[[int]$id.Substring(1)]
        $tick = Get-LiveScenarioTick $segment ([int]$offset)
        @{ Id=$id; Copy=[int]$copy; IntakeTick=$tick; TargetMinusIntake=$offer.TargetTick-$tick
            PrecedesOrdinaryEligibility=($tick -lt $offer.EligibleTick) }
    }
    $steps = foreach ($line in $vector.Steps) {
        $offset,$before,$after,$hits,$began,$cue = $line.Split(' ')
        @{
            Offset=[int]$offset; Tick=(Get-LiveScenarioTick $segment ([int]$offset))
            BeforeXmm=[int]$before; Xmm=[int]$after; Hits=[int]$hits; Owner='A'
            ContactBegan=($began -ceq '1'); CueCommitted=($cue -ceq '1')
        }
    }
    @{
        Scope='live01-supplemental-gameplay-data'; Mode=$Mode; Leg=$leg; Runnable=$false
        Feature=$TrialPins.Feature; ProjectSchema=3; ProfileSha256=$TrialPins.SupplementalGameplayProfileSha256
        VectorSha256=$vectorSha256; Commit=$Plan.Commit; ProtocolSha256=$Plan.ProtocolSha256
        ArtifactSha256=$artifacts; AnchorObservation=$source; FinalTick=$final
        Projection=@{
            Leg=$leg; Runnable=$false; AnchorTick=$anchor; SegmentAnchorTick=$segment
            FirstABaselineByTick=(Get-LiveScenarioTick $anchor 20)
            OwnershipTick=(Get-LiveScenarioTick $anchor 184)
            PassiveBBaselineByTick=(Get-LiveScenarioTick $anchor 784)
            Baseline=$oracle.Baseline; OrdinaryARows=@(Get-LiveSupplementalGameplayAuthorRows $anchor $segment); Offers=@($offers)
            LogicalIntakeWindows=@($windows); ExpectedSteps=@($steps)
            InputEffects=$vector.InputEffects; Drops=$vector.Drop; CoalescedCopies=$vector.CoalescedCopies
            CueRequires=$vector.CueRequires
            OriginalKeyFields=@('session','player','epoch','sequence','action','target')
            PriorConfirmationRequired=$true; ActualSourceReceiptRequiresExactSlot=$true
            RawRetryRequiresObservedSourceAndDisposition=$true
        }
    }
}

function ConvertTo-LiveSupplementalGameplayAdapter {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable] $Candidate)

    $projection = $Candidate.Projection
    if ($Candidate.Scope -cne 'live01-supplemental-gameplay-data' -or
        $Candidate.Runnable -isnot [bool] -or $Candidate.Runnable -or
        $Candidate.Leg -cnotin @('zero','impaired') -or $projection.Leg -cne $Candidate.Leg -or
        $projection.SegmentAnchorTick -ne (Get-LiveScenarioTick $projection.AnchorTick 812) -or
        $Candidate.FinalTick -ne (Get-LiveScenarioTick $projection.AnchorTick 869) -or
        $projection.OrdinaryARows.Count -ne 6) { throw 'Require the held fixed-window supplemental gameplay candidate' }

    $rows = @(Get-LiveSupplementalGameplayAuthorRows $projection.AnchorTick $projection.SegmentAnchorTick)
    $text = ($rows -join [char]10) + [char]10
    if ((($projection.OrdinaryARows -join [char]10) + [char]10) -cne $text) { throw 'Supplemental authored input rows changed' }
    $bytes = [Text.Encoding]::ASCII.GetBytes($text)
    $script = @{
        FileName="supplemental-gameplay-$($Candidate.Leg)-A.txt"
        Bytes=$bytes; Sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    }
    $signals = [ordered]@{
        'supplemental-a-baseline' = @{ Kind='FirstBaseline'; SourceRole='A'; Stream='stdout'; Attempt=1; ByTick=$projection.FirstABaselineByTick }
        'supplemental-a-owned' = @{ Kind='ConfirmedTick'; SourceRole='A'; Stream='stdout'; Tick=$projection.OwnershipTick }
        'supplemental-b-baseline' = @{ Kind='FirstBaseline'; SourceRole='B'; Stream='stdout'; Attempt=1; ByTick=$projection.PassiveBBaselineByTick }
        'supplemental-drain' = @{ Kind='ConfirmedTick'; SourceRole='Host'; Stream='trace'; Tick=$Candidate.FinalTick }
    }

    # The session adapter owns both client final waits and checks real closure before stop.
    @{
        Runnable=$false; Leg=$Candidate.Leg; ScratchChild="supplemental-gameplay-$($Candidate.Leg)"
        BeforeB='supplemental-a-owned'; Script=$script; Signals=$signals
        RequiredFinal=@{
            Roles=@('Host','A','B'); FirstTick=$projection.SegmentAnchorTick; FinalTick=$Candidate.FinalTick
            SamplesPerRole=58; ExactConfirmedTicks=$true
        }
        PostAnchorSteps=@(
            @{ Action='Start'; Role='A'; Player='A'; Attempt=1; Participant='A:1'; ScriptName=$script.FileName; ScriptSha256=$script.Sha256 }
            @{ Action='Wait'; Role='A'; Signal='supplemental-a-baseline' }
            @{ Action='Wait'; Role='A'; Signal='supplemental-a-owned' }
            @{ Action='Start'; Role='B'; Player='B'; Attempt=1; Participant='B:1' }
            @{ Action='Wait'; Role='B'; Signal='supplemental-b-baseline' }
            @{ Action='Wait'; Role='Host'; Signal='supplemental-drain' }
        )
        FinishSteps=@(
            @{ Action='Stop'; Role='B'; Attempt=1; Mode='Clean' }
            @{ Action='Stop'; Role='A'; Attempt=1; Mode='Clean' }
            @{ Action='Stop'; Role='Host'; Mode='Clean' }
        )
    }
}
