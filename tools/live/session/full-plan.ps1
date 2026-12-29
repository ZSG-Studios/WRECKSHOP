#Requires -Version 7.2
# Audited public planner projection. The original scratch writer is replaced with a pure reference check.
function Get-PK39ScenarioTick([long]$AnchorTick,[int]$Offset) {
    if ($AnchorTick -lt 0 -or $Offset -lt 0 -or $AnchorTick -gt ([long]::MaxValue - $Offset)) {
        throw 'Invalid authority tick for the live scenario'
    }
    $AnchorTick + $Offset
}

function Get-PK39ScenarioInput([hashtable]$Scenario,[string]$Participant,[long]$AnchorTick) {
    if ($Scenario.SchemaVersion -ne 1 -or $Scenario.TickRateHz -ne 60 -or $Scenario.InputLeadTicks -ne 6) {
        throw 'Unexpected live scenario input contract'
    }
    if (!$Scenario.Scripts.ContainsKey($Participant) -or !($Scenario.Scripts.Keys -ccontains $Participant)) {
        throw "No input script for $Participant"
    }
    $previous = -1L
    foreach ($block in $Scenario.Scripts[$Participant]) {
        $count = if ($block.ContainsKey('Count')) { $block['Count'] } else { 1 }
        if ($block.Action -cnotin @('take','release','left','right') -or
            $block.Tick -isnot [int] -or $block.Tick -lt $Scenario.InputLeadTicks -or
            $count -isnot [int] -or $count -lt 1 -or $count -gt 20 -or
            ($count -gt 1 -and $block.Action -cin @('take','release'))) {
            throw "Invalid input block for $Participant"
        }
        for ($i = 0; $i -lt $count; $i++) {
            $target = Get-PK39ScenarioTick $AnchorTick ($block.Tick + $i)
            if ($target -le $previous) { throw "Invalid target ordering for $Participant" }
            $previous = $target
            $send = $target - $Scenario.InputLeadTicks
            '{0} {1} {2}' -f $send.ToString([Globalization.CultureInfo]::InvariantCulture),
                $target.ToString([Globalization.CultureInfo]::InvariantCulture),$block.Action
        }
    }
}

function New-PK39ScenarioProjection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable] $Scenario,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Pins,
        [Parameter(Mandatory)][string] $ScratchDirectory,
        [Parameter(Mandatory)][System.Collections.IDictionary] $ScriptReferences,
        [Parameter(Mandatory)][ValidateRange(1,[long]::MaxValue)][long] $AnchorTick
    )

    if ($Scenario.SchemaVersion -ne 1 -or $Scenario.Experience -cne 'movement' -or $Scenario.TickRateHz -ne 60 -or
        $Scenario.BeforeB -cne 'a-exit' -or $Scenario.Samples.Count -ne 25) {
        throw 'Expected the frozen first-playable scenario'
    }

    $hookSha = $Pins.HookSha256 ?? $Pins.ConnectionHooksSha256
    if ($Pins.HookSha256 -and $Pins.ConnectionHooksSha256 -and $Pins.HookSha256 -cne $Pins.ConnectionHooksSha256) {
        throw 'Conflicting connection-hook pins'
    }
    if ($Pins.Commit -cnotmatch '\A[0-9a-f]{40}\z' -or $Pins.ProtocolSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $hookSha -cnotmatch '\A[0-9A-F]{64}\z') { throw 'Require reviewed revision, protocol and connection-hook pins' }
    $artifactPins = [ordered]@{}
    foreach ($key in 'client','server','worker','module') {
        if ($Pins.ArtifactSha256 -isnot [System.Collections.IDictionary] -or
            $Pins.ArtifactSha256[$key] -cnotmatch '\A[0-9A-F]{64}\z') { throw "Require reviewed $key artifact pin" }
        $artifactPins[$key] = $Pins.ArtifactSha256[$key]
    }

    $roles = [ordered]@{'A:1'='A'; 'B:1'='B'; 'B:2'='BClean'; 'B:3'='BCrash'}
    $inputs = [ordered]@{}
    foreach ($participant in 'A:1','B:1','B:2') {
        $rows = @(Get-PK39ScenarioInput $Scenario $participant $AnchorTick)
        if (!$rows.Count) { throw "Missing public inputs for $participant" }
        $inputs[$participant] = $rows
    }
    if ($Scenario.Scripts.Count -ne $inputs.Count) { throw 'Unexpected scenario input set' }

    $samples = @{}
    foreach ($sample in $Scenario.Samples) {
        if ($sample.Id -cnotmatch '\A[a-z][a-z0-9-]+\z' -or $samples.ContainsKey($sample.Id)) {
            throw "Invalid or duplicate checkpoint: $($sample.Id)"
        }
        $samples[$sample.Id] = $sample
    }
    $signals = [ordered]@{
        'host-ready' = @{Kind='HostReady'; SourceRole='Host'; Stream='trace'}
        'blank-menu-camera' = @{Kind='BlankMenuCamera'; SourceRole='Blank'}
    }
    $active = @{}
    $usedRoles = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $protected = [Collections.Generic.List[string]]::new()
    $waited = [Collections.Generic.List[string]]::new()
    $steps = foreach ($source in $Scenario.Steps) {
        $step = $source.Clone()
        if ($source.ContainsKey('Before')) {
            $step.BeforeTick = Get-PK39ScenarioTick $AnchorTick $source.Before
            $step.Remove('Before')
        }
        switch -CaseSensitive ($source.Action) {
            'Start' {
                if ($active.ContainsKey($source.Role)) { throw "Role already active: $($source.Role)" }
                $processRole = $source.Role
                if ($source.Role -cin @('A','B')) {
                    if (!$active.ContainsKey('Host')) { throw 'Client start requires Host' }
                    $participant = '{0}:{1}' -f $source.Role,$source.Attempt
                    if ($roles.Keys -cnotcontains $participant) { throw "Unknown participant $participant" }
                    if ($source.Role -ceq 'B' -and !$waited.Contains($Scenario.BeforeB)) {
                        throw 'Require observed A exit checkpoint before starting B'
                    }
                    $processRole = $roles[$participant]
                    $requiredScript = if ($inputs.Contains($participant)) { $participant }
                    if ($source.Script -cne $requiredScript) { throw "Wrong script for $participant" }
                    $step.Player = $source.Role
                    $step.Participant = $participant
                    $step.Remove('Script')
                } elseif ($source.Role -cne 'Host' -or $usedRoles.Count) {
                    throw 'Movement sequence must start with one Host'
                }
                if (!$usedRoles.Add($processRole)) { throw "Duplicate process role $processRole" }
                $active[$source.Role] = @{Role=$processRole; Attempt=$source.Attempt}
                $step.Role = $processRole
            }
            'Wait' {
                $process = $active[$source.Role]
                if (!$process) { throw "Wait role is not active: $($source.Role)" }
                $step.Role = $process.Role
                if ($source.Signal -cne 'host-ready') {
                    $sample = $samples[$source.Signal]
                    if (!$sample -or $signals.Contains($source.Signal)) { throw "Unknown or repeated wait $($source.Signal)" }
                    $signal = @{SourceRole=$process.Role; Stream=if ($process.Role -ceq 'Host') { 'trace' } else { 'stdout' }}
                    if ($sample.ContainsKey('By')) {
                        if ($sample.Attempt -cne ('{0}:{1}' -f $source.Role,$process.Attempt)) {
                            throw "Baseline targets the wrong attempt: $($source.Signal)"
                        }
                        $signal.Kind = 'FirstBaseline'
                        $signal.Attempt = $process.Attempt
                        $signal.ByTick = Get-PK39ScenarioTick $AnchorTick $sample.By
                    } else {
                        $signal.Kind = 'ConfirmedTick'
                        $signal.Tick = Get-PK39ScenarioTick $AnchorTick $sample.Tick
                    }
                    if ($sample.ContainsKey('RequiresPeerExpiry')) {
                        $expiry = $sample.RequiresPeerExpiry
                        if ($source.Signal -cne 'b-crash-away' -or $expiry.Attempt -cne 'B:2' -or
                            $expiry.TimeoutSeconds -ne 10 -or $active.ContainsKey('B') -or $expiry.Before -ge $sample.Tick) {
                            throw 'Wrong crash expiry prerequisite'
                        }
                        $signal.Kind = 'ConfirmedTickAfterPeerExpiry'
                        $signal.RequiresPeerExpiry = @{
                            Player = 'B'
                            Attempt = 2
                            ProcessRole = $roles[$expiry.Attempt]
                            TimeoutSeconds = $expiry.TimeoutSeconds
                            BeforeTick = Get-PK39ScenarioTick $AnchorTick $expiry.Before
                        }
                    }
                    $signals[$source.Signal] = $signal
                    $waited.Add($source.Signal)
                } elseif ($process.Role -cne 'Host') { throw 'Host readiness must come from Host' }
            }
            'Stop' {
                $process = $active[$source.Role]
                if (!$process -or $source.Attempt -ne $process.Attempt -or $source.Mode -cnotin @('Clean','Crash')) {
                    throw "Wrong stop for $($source.Role)"
                }
                $step.Role = $process.Role
                $active.Remove($source.Role)
            }
            'Control' {
                if ($source.Role -cne 'Host' -or !$active.ContainsKey('Host') -or !$samples.ContainsKey($source.Control) -or
                    !$step.ContainsKey('BeforeTick')) { throw "Invalid protected control $($source.Control)" }
                $step.Provider = 'Daybreak'
                $protected.Add($source.Control)
            }
            default { throw "Unknown scenario action: $($source.Action)" }
        }
        $step
    }
    if ($active.Count -or $usedRoles.Count -ne 5 -or
        ($waited -join '|') -cne ($Scenario.Samples.Id -join '|')) {
        throw 'Incomplete process sequence or reordered checkpoints'
    }

    $scripts = [ordered]@{}
    if ($ScriptReferences.Count -ne $inputs.Count) { throw 'Wrong original script membership.' }
    foreach ($participant in $inputs.Keys) {
        $ref = $ScriptReferences[$participant]
        $role = $roles[$participant]
        $path = [IO.Path]::Combine($ScratchDirectory, 'scenario-inputs', "$role.txt")
        $bytes = [Text.Encoding]::ASCII.GetBytes(($inputs[$participant] -join [char]10) + [char]10)
        if ($ref -isnot [Collections.IDictionary] -or $ref.Count -ne 3 -or $ref.Role -cne $role -or
            $ref.Path -isnot [string] -or $ref.Sha256 -isnot [string] -or $ref.Role -isnot [string] -or
            $ref.Path -cne $path -or (Get-PK39Sha256 $bytes) -cne $ref.Sha256) {
            throw "Missing or displaced original script reference for $participant."
        }
        $scripts[$participant] = @{Path=$path; Sha256=$ref.Sha256}
    }
    foreach ($step in $steps) {
        if ($step.Action -ceq 'Start' -and $step.Participant -and $scripts.Contains($step.Participant)) {
            $step.Script = $scripts[$step.Participant].Path
            $step.ScriptSha256 = $scripts[$step.Participant].Sha256
        }
    }

    @{
        SchemaVersion = $Scenario.SchemaVersion
        Subject = $Scenario.Subject
        Experience = $Scenario.Experience
        Commit = $Pins.Commit
        ProtocolSha256 = $Pins.ProtocolSha256
        ConnectionHooksSha256 = $hookSha
        ArtifactSha256 = $artifactPins
        BeforeB = $Scenario.BeforeB
        AnchorTick = $AnchorTick
        MinimumAnchorLeadTicks = $Scenario.MinimumAnchorLeadTicks
        BlankSteps = $Scenario.BlankSteps
        Steps = $steps
        Signals = $signals
        Scripts = $scripts
        ProtectedControls = $protected.ToArray()
    }
}


function Get-PK39Sha256([byte[]] $Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))
}

function Assert-PK39Bytes([byte[]] $Bytes,[string] $Digest,[string] $Label) {
    if (!$Bytes.Length -or $Digest -cnotmatch '\A[0-9A-F]{64}\z' -or (Get-PK39Sha256 $Bytes) -cne $Digest) {
        throw "Missing or changed reviewed $Label bytes."
    }
}

function Read-PK39Data([byte[]] $Bytes) {
    $tokens = $errors = $null
    $text = [Text.UTF8Encoding]::new($false,$true).GetString($Bytes).TrimStart([char]0xFEFF)
    $ast = [Management.Automation.Language.Parser]::ParseInput($text,[ref]$tokens,[ref]$errors)
    $statements = @($ast.EndBlock.Statements)
    if ($errors.Count -or $statements.Count -ne 1 -or $ast.ParamBlock -or $ast.BeginBlock -or
        $ast.ProcessBlock -or $statements[0] -isnot [Management.Automation.Language.PipelineAst] -or
        $statements[0].PipelineElements.Count -ne 1 -or $statements[0].PipelineElements[0].Redirections.Count) {
        throw 'Expected one literal reviewed data table.'
    }
    $table = $statements[0].PipelineElements[0].Expression
    if ($table -isnot [Management.Automation.Language.HashtableAst]) { throw 'Expected one literal reviewed data table.' }
    $table.SafeGetValue()
}

function New-PK39FullDisplayReview {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][byte[]] $ReviewReceiptBytes,
        [Parameter(Mandatory)][string] $ReviewReceiptSha256,
        [Parameter(Mandatory)][byte[]] $ScenarioBytes,
        [Parameter(Mandatory)][byte[]] $PlannerBytes,
        [Parameter(Mandatory)][byte[]] $InputBytes,
        [Parameter(Mandatory)][byte[]] $ExpectedBytes,
        [Parameter(Mandatory)][byte[]] $AnnotationBytes,
        [Parameter(Mandatory)][string] $AnnotationSha256,
        [object] $ControlExercise,
        [byte[]] $MapBytes
    )
    $split = $PSBoundParameters.ContainsKey('ControlExercise') -or $PSBoundParameters.ContainsKey('MapBytes')
    if ($split -and ($ControlExercise -isnot [string] -or $ControlExercise -cne 'FullDisplay' -or !$MapBytes)) {
        throw 'Selected Full display review requires the independent FullDisplay exercise and authored map.'
    }
    Assert-PK39Bytes $ReviewReceiptBytes $ReviewReceiptSha256 'materialization receipt'
    $review = [Text.UTF8Encoding]::new($false,$true).GetString($ReviewReceiptBytes) | ConvertFrom-Json -AsHashtable
    if ($review.Schema -isnot [long] -or $review.Schema -ne 1 -or $review.Mode -cne 'Full' -or
        $review.AnchorTick -isnot [long] -or $review.AnchorSourceTick -isnot [long] -or
        $review.AnchorLeadTicks -isnot [long] -or $review.AnchorSourceTick -lt 1 -or
        $review.AnchorLeadTicks -ne 2700 -or $review.AnchorSourceTick -gt ([long]::MaxValue - 2700) -or
        $review.AnchorTick -ne ($review.AnchorSourceTick + $review.AnchorLeadTicks) -or
        $review.ScratchDirectory -isnot [string] -or
        $review.ScratchDirectory -cnotmatch '^[A-Za-z]:\\[^\\/:]+(?:\\[^\\/:]+)*\\\.data\\testing\\experiences\\movement\\multiplayer\\\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}(?:_[0-9]+)?(?:-[a-z0-9-]+)?$' -or
        $review.ScratchDirectory -match '(?:^|\\)\.{1,2}(?:\\|$)') {
        throw 'Missing or displaced reviewed Full anchor or original scratch path.'
    }
    if ($review.PlannerSha256 -cne 'F57B45E55D4F140EF92A3B0B5335E5C0991C527BD70400AE4EF75E57B48DEB06' -or
        $review.InputSha256 -cne '6439D21CA7DC98C8FBE012DB7F101994743CA3B52F0E6E2C6E0450F01B01FE54' -or
        $review.ScenarioSha256 -cne '71925F8791A25B3FFA221246EC30FD965DDEBFB7650C060CAA31BABE9C72CCC7' -or
        $review.ExpectedSha256 -cne '1F10D9FA5DE7F553E5071427FD91A59FF7401ABD5474738ABA0AECAD9EC76FE4') {
        throw 'Reviewed source preimage is outside the audited Full projection.'
    }
    Assert-PK39Bytes $ScenarioBytes $review.ScenarioSha256 'scenario'
    Assert-PK39Bytes $PlannerBytes $review.PlannerSha256 'planner'
    Assert-PK39Bytes $InputBytes $review.InputSha256 'input planner'
    Assert-PK39Bytes $ExpectedBytes $review.ExpectedSha256 'expected inventory'
    Assert-PK39Bytes $AnnotationBytes $AnnotationSha256 'annotation'
    $scenario = Read-PK39Data $ScenarioBytes
    $expected = Read-PK39Data $ExpectedBytes
    $recipientCount = 0
    foreach ($sample in $expected.Samples) { $recipientCount += @($sample.To).Count }
    if ($expected.Scope -cne 'windows-live' -or $expected.Samples.Count -ne 25 -or $recipientCount -ne 44 -or
        ($expected.Samples.Id -join '|') -cne ($scenario.Samples.Id -join '|') -or
        [Math]::Max(2700,$scenario.MinimumAnchorLeadTicks) -ne $review.AnchorLeadTicks) {
        throw 'Reviewed Full 25/44 checkpoint inventory or anchor contract differs.'
    }
    if ($split) {
        $projection = New-PK39D29Projection -Case $ControlExercise -ScenarioBytes $ScenarioBytes -MapBytes $MapBytes `
            -ExpectedBytes $ExpectedBytes -Pins $review.Pins -ScratchDirectory $review.ScratchDirectory `
            -ScriptReferences $review.Scripts -AnchorTick $review.AnchorTick
        Assert-PK39D29Annotation $projection $AnnotationBytes $AnnotationSha256 $ControlExercise
        $plan = $projection.OriginalPlan
    } else {
        $plan = New-PK39ScenarioProjection -Scenario $scenario -Pins $review.Pins -ScratchDirectory $review.ScratchDirectory -ScriptReferences $review.Scripts -AnchorTick $review.AnchorTick
    }
    $fullDisplayReview = @{PlanBytes=[byte[]]$AnnotationBytes.Clone();PlanSha256=$AnnotationSha256;OriginalPlan=$plan}
    if ($split) { $fullDisplayReview.ControlExercise = $ControlExercise }
    @{
        FullDisplayReview = $fullDisplayReview
        Expected = $expected
        AnchorSourceTick = $review.AnchorSourceTick
        AnchorLeadTicks = $review.AnchorLeadTicks
    }
}

function Invoke-PK39FullAnnotation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][scriptblock] $Reader,
        [Parameter(Mandatory)][System.Collections.IDictionary] $ReaderArguments,
        [Parameter(Mandatory)][hashtable] $Prepared
    )
    if ($ReaderArguments.Contains('FullDisplayReview') -or $ReaderArguments.Contains('Expected') -or
        $ReaderArguments.Contains('Plan') -or $ReaderArguments.Launcher.mode -cne 'Full' -or
        $ReaderArguments.Receipt.mode -cne 'Full' -or
        $ReaderArguments.Launcher.anchorTick -ne $Prepared.FullDisplayReview.OriginalPlan.AnchorTick -or
        $ReaderArguments.Launcher.anchorSourceTick -ne $Prepared.AnchorSourceTick -or
        $ReaderArguments.Launcher.anchorLeadTicks -ne $Prepared.AnchorLeadTicks) {
        throw 'Closed reader arguments differ from the independent Full anchor or replace reviewed inputs.'
    }
    $review = $Prepared.FullDisplayReview
    $plan = [Text.UTF8Encoding]::new($false,$true).GetString($review.PlanBytes) | ConvertFrom-Json -AsHashtable
    & $Reader @ReaderArguments -Plan $plan -Expected $Prepared.Expected -FullDisplayReview $review
}

# Project the candidate only. Exact serialized bytes still need independent review and a separate digest.
function New-LiveFullDisplayReviewInput {
    param([Parameter(Mandatory)][hashtable] $ReviewedInputs)

    $Prepared = New-PK39FullDisplayReview @ReviewedInputs

    $planReview = [ordered]@{
        PlanSha256 = $Prepared.FullDisplayReview.PlanSha256
        OriginalPlan = $Prepared.FullDisplayReview.OriginalPlan
        Expected = $Prepared.Expected
        AnchorSourceTick = $Prepared.AnchorSourceTick
        AnchorLeadTicks = $Prepared.AnchorLeadTicks
    }
    if ($Prepared.FullDisplayReview.ContainsKey('ControlExercise')) {
        $planReview.ControlExercise = $Prepared.FullDisplayReview.ControlExercise
    }
    $planReview
}

# Independent authored claims only. The caller supplies the explicitly reviewed case
# from the original setup. This projection does not select or perform any operation.
function New-PK39D29Projection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object] $Case,
        [Parameter(Mandatory)][byte[]] $ScenarioBytes,
        [Parameter(Mandatory)][byte[]] $MapBytes,
        [Parameter(Mandatory)][byte[]] $ExpectedBytes,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Pins,
        [Parameter(Mandatory)][string] $ScratchDirectory,
        [Parameter(Mandatory)][System.Collections.IDictionary] $ScriptReferences,
        [Parameter(Mandatory)][ValidateRange(1,[long]::MaxValue)][long] $AnchorTick
    )
    if ($Case -isnot [string] -or $Case -cnotin 'FullDisplay','AddonDenial') { throw 'Expected an exact reviewed D29 case' }
    Assert-PK39Bytes $ScenarioBytes '71925F8791A25B3FFA221246EC30FD965DDEBFB7650C060CAA31BABE9C72CCC7' 'stock first-playable scenario'
    Assert-PK39Bytes $MapBytes '49C0AF6B165AACD0A3B114179E892C09DA1BFF6C4115098447DDF4E957395838' 'SH50 authored D29 map'
    Assert-PK39Bytes $ExpectedBytes '1F10D9FA5DE7F553E5071427FD91A59FF7401ABD5474738ABA0AECAD9EC76FE4' 'independent Full inventory'
    $scenario = Read-PK39Data $ScenarioBytes
    $expected = Read-PK39Data $ExpectedBytes
    if ($expected.Samples.Count -ne 25 -or @($expected.Samples | ForEach-Object To).Count -ne 44 -or
        ($expected.Samples.Id -join '|') -cne ($scenario.Samples.Id -join '|')) {
        throw 'Independent D29 25/44 inventory differs'
    }

    $map = Read-PK39Data $MapBytes
    $split = $map.DisplaySeparation
    if ($scenario.ContainsKey('DisplaySeparation') -or $map.Count -ne 1 -or
        $split.Subject -cne 'per-player-display' -or $split.SeparateSubject -cne 'addon-read-denial' -or
        $split.ResumeMovementBefore -ne 1280 -or $split.DisplayFences.Count -ne 3 -or
        ($split.DenialControls -join '|') -cne 'position-hidden|contact-hidden|grants-restored') {
        throw 'Unexpected stock scenario or D29 map shape'
    }

    $base = New-PK39ScenarioProjection -Scenario $scenario -Pins $Pins -ScratchDirectory $ScratchDirectory -ScriptReferences $ScriptReferences -AnchorTick $AnchorTick
    $controls = @($base.Steps | Where-Object Action -CEQ 'Control')
    $names = 'addon-disabled','movement-denied','position-hidden','contact-hidden','grants-restored',
        'expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control'
    $offsets = 1120,1200,1280,1360,1440,1520,1600,1680,1760,1840
    if ($base.Steps.Count -ne 46 -or ($controls.Control -join '|') -cne ($names -join '|')) {
        throw 'Original D29 operation order differs'
    }
    for ($i=0; $i -lt $controls.Count; $i++) {
        $entry = $controls[$i]
        if ($entry.Role -cne 'Host' -or $entry.Provider -cne 'Daybreak' -or
            $entry.BeforeTick -ne (Get-PK39ScenarioTick $AnchorTick $offsets[$i])) {
            throw "Original D29 operation actor or cutoff differs at operation $($i+1)"
        }
    }
    if ($Case -ceq 'AddonDenial') {
        $plan = $base.Clone()
        $plan.D29Exercise = $Case
        return @{Case=$Case;Plan=$plan;OriginalPlan=$base;DenialBeginOffset=1361;DenialAcknowledgementDeadlineOffset=1376}
    }

    # Retain native audience presentation schedule independently of ordinary operation 3.
    $scheduleRows = for ($i=0; $i -lt 3; $i++) {
        $name = ('HidePosition','HideContact','Restore')[$i]
        $wake = (1240,1320,1400)[$i]
        $fence = (1280,1360,1440)[$i]
        $prior = (1214,1294,1376)[$i]
        $sample = (1294,1376,1469)[$i]
        $authored = $split.DisplayFences[$i]
        if ($authored.Step -cne $name -or $authored.Wake -ne $wake -or $authored.Before -ne $fence -or
            $authored.Prior -cne ('movement-denied','position-hidden','contact-hidden')[$i] -or
            $authored.Sample -cne ('position-hidden','contact-hidden','grants-restored')[$i]) {
            throw 'Independent D29 display schedule differs from the authored map'
        }
        [ordered]@{
            Step=$name; PriorTick=(Get-PK39ScenarioTick $AnchorTick $prior)
            WakeTick=(Get-PK39ScenarioTick $AnchorTick $wake); BeforeTick=(Get-PK39ScenarioTick $AnchorTick $fence)
            SampleTick=(Get-PK39ScenarioTick $AnchorTick $sample)
        }
    }
    $resume = $controls[4].Clone()
    $resume.BeforeTick = Get-PK39ScenarioTick $AnchorTick 1280
    $steps = @(foreach ($step in $base.Steps) {
        if ($step.Action -cne 'Control' -or $step.Control -cnotin 'position-hidden','contact-hidden','grants-restored') {
            $step
        } elseif ($step.Control -ceq 'position-hidden') {
            $resume
        }
    })
    $plan = $base.Clone()
    $plan.D29Exercise = $Case
    $plan.Steps = $steps
    $plan.ProtectedControls = @($steps | Where-Object Action -CEQ 'Control' | ForEach-Object Control)
    $plan.FullDisplay = [ordered]@{SchemaVersion=1;AnchorTick=$AnchorTick;Requests=@($scheduleRows)}
    @{Case=$Case;Plan=$plan;OriginalPlan=$base;Expected=$expected;ResumeMovementBeforeTick=$resume.BeforeTick}
}

# Bind a genuine reviewed annotation to the independent case by exact canonical equality.
# The external plan hash and actual-run case identity remain the owner's inputs.
function Assert-PK39D29Annotation($Projection, [byte[]] $AnnotationBytes, [string] $ReviewedAnnotationSha256, $ReviewedCase) {
    if ($ReviewedCase -isnot [string] -or $ReviewedCase -cnotin 'FullDisplay','AddonDenial' -or
        $Projection.Case -isnot [string] -or $Projection.Case -cne $ReviewedCase -or
        $Projection.Plan.D29Exercise -isnot [string] -or $Projection.Plan.D29Exercise -cne $ReviewedCase) {
        throw 'Independent D29 projection selection differs'
    }
    Assert-PK39Bytes $AnnotationBytes $ReviewedAnnotationSha256 'independently reviewed D29 annotation'
    $actual = [Text.UTF8Encoding]::new($false,$true).GetString($AnnotationBytes) | ConvertFrom-Json -AsHashtable
    if ($actual.D29Exercise -isnot [string] -or $actual.D29Exercise -cne $ReviewedCase) {
        throw 'Original D29 annotation selection differs'
    }
    $left = ConvertTo-LiveDisplayPlanCanonical $Projection.Plan | ConvertTo-Json -Compress -Depth 32
    $right = ConvertTo-LiveDisplayPlanCanonical $actual | ConvertTo-Json -Compress -Depth 32
    if ($left -cne $right) { throw 'Independent D29 plan projection differs' }
}
