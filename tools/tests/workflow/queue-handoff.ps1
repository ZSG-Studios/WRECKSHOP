#Requires -Version 7.2
# Synthetic queue and owner records only. Run directly in PowerShell.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../workflow/queue-handoff.ps1"

$queue = @'
## Stage 7 · Example
### Stage 7 workflow reservations
23:59 UTC Original reservation
### Stage 7 assignments
2001-01-02 00:00 UTC · S7-B · Producer READY. Authorized continuation.
2001-01-01 23:58:00 UTC · S7-A · Producer READY. Original.
2001-01-01 23:58:30 UTC · S7-C · Waiting Owner READY. Needs original.
### Stage 7 activity
2001-01-01 23:59:00 UTC · S7-C · Wrong READY. Narrative.
## Stage 6 · History
### Stage 7 assignments
2001-01-01 23:58:00 UTC · S7-A · Wrong READY. Historical.
'@
$view = Get-HandoffView $queue 7
$ledger = [Collections.Generic.HashSet[string]]::new()
$failure = 'E0C0E4C63BE15E4BA40E09567092CAA7287E8D845653C43ECAB0533941ED10CF'
$firstUtc = '2001-01-01T23:59:00Z'
$scope = 'A' * 64
$inputs = 'B' * 64
$receipt = 'C' * 64
$other = 'D' * 64

function New-SampleEvent {
    $a = $view.Products['S7-A'].Pin
    $b = $view.Products['S7-B'].Pin
    $c = $view.Products['S7-C'].Pin
    @{
        Control = 'allowed'
        Claim = 'free'
        OtherGates = 'verified'
        Original = @{
            Id = 'S7-A'; Owner = 'Producer'; Assignment = $a; Scope = $scope
            Delivery = 'one'; Pickup = 'one'; DeliveryState = 'once'
            State = 'held-before-command'; Invoked = 0; Failure = $failure
        }
        Successor = @{
            Id = 'S7-B'; Owner = 'Producer'; Assignment = $b; Scope = $scope
            Delivery = 'two'; Pickup = 'two'; DeliveryState = 'once'
            State = 'passed-released'; Exact = $true; Receipt = $receipt
        }
        Waiter = @{
            Id = 'S7-C'; Owner = 'Waiting Owner'; Assignment = $c; Expected = $scope
            Delivery = 'three'; Pickup = 'three'; DeliveryState = 'once'
            State = 'waiting'; On = 'S7-A'; Inputs = $inputs
        }
        Authority = @{
            By = 'MAIN'; Explicit = $true; From = 'S7-A'; To = 'S7-B'; For = 'S7-C'
            Scope = $scope; WaiterInputs = $inputs; Workflow = $view.Workflow
            Assignment = $b; OriginalAssignment = $a; WaiterAssignment = $c
        }
        Review = @{
            By = 'MAIN'; Verified = $true; Task = 'S7-B'; Failure = $failure
            Receipt = $receipt; Scope = $scope
        }
    }
}

# Freeze expectations before exercising transitions. Each case runs exactly once.
$expected = @(
    'parallel-rematch','busy-excluded','no-capacity','duplicate-bundle',
    'roster-replaced','owner-freed','producer-released','stable-facts',
    'current-section','unchanged','no-terminal','await-review','changed-release','first-clock',
    'acknowledged','restart','unrelated-row','both-sections','reservation','duplicate-row','unchanged-invalid',
    'unknown-stage','missing-ledger','original-failed','already-invoked','unknown-invocation',
    'clock-replaced','implicit-authority','wrong-successor','wrong-owner','changed-scope',
    'changed-inputs','missing-pickup','duplicate-delivery','failed-release','wrong-receipt',
    'missing-review','not-exact','other-gate','busy','paused','denied','running','complete',
    'source-moved','source-display','source-history','source-stage','source-generation',
    'source-duplicate','source-held','source-owner','source-row','source-terminal','source-unreleased'
)
$passed = [Collections.Generic.HashSet[string]]::new()
function Assert-Case([string]$Name, [bool]$Condition) {
    if ($Name -cnotin $expected -or !$passed.Add($Name)) { throw "Unexpected or duplicate case $Name" }
    if (!$Condition) { throw "Failed case $Name" }
}
function Assert-Reason($Name, $Reason, $Record, $Snapshot = $view, $Seen = $ledger) {
    $answer = Resolve-QueueHandoff $Snapshot $Record $Seen
    if ($answer.Reason -cne $Reason) { throw "$Name expected $Reason, got $($answer.Reason)" }
    Assert-Case $Name ($answer.Failure -ceq $Record.Original.Failure -and
        ($Reason -ceq 'already-reviewed' -or $null -eq $answer.Key))
}

$bundles = @(
    @{ Id='A'; EligibleOwners=@('one','two') }
    @{ Id='B'; EligibleOwners=@('one','three') }
    @{ Id='C'; EligibleOwners=@('one','three') }
    @{ Id='D'; EligibleOwners=@('busy') }
)
$plan = Get-ParallelWorkPlan $bundles @('one','two','three')
Assert-Case 'parallel-rematch' ($plan.ByOwner.Count -eq 3 -and $plan.ByOwner.two -eq 'A' -and
    'B' -in $plan.ByOwner.Values -and 'C' -in $plan.ByOwner.Values)
Assert-Case 'busy-excluded' ($plan.Unmatched.Count -eq 1 -and $plan.Unmatched[0] -eq 'D')
$emptyPlan = Get-ParallelWorkPlan $bundles @()
Assert-Case 'no-capacity' ($emptyPlan.ByOwner.Count -eq 0 -and $emptyPlan.Unmatched.Count -eq 4)
$rejected = $false
try { $null = Get-ParallelWorkPlan ($bundles + $bundles) @('one') }
catch { $rejected = $_.Exception.Message -eq 'Missing or duplicate work ID' }
Assert-Case 'duplicate-bundle' $rejected

$initial = Get-HandoffView $queue 7 'original' @('A busy','B free') @('writer held')
$replacement = Get-HandoffView $queue 7 'replacement' @('A busy','B free') @('writer held')
$freed = Get-HandoffView $queue 7 'original' @('A free','B free') @('writer held')
$released = Get-HandoffView $queue 7 'original' @('A busy','B free') @('writer released')
$reordered = Get-HandoffView $queue 7 'original' @('B free','A busy') @('writer held')
Assert-Case 'roster-replaced' (Compare-HandoffView $initial $replacement).Rebalance
Assert-Case 'owner-freed' (Compare-HandoffView $initial $freed).Rebalance
Assert-Case 'producer-released' (Compare-HandoffView $initial $released).Rebalance
Assert-Case 'stable-facts' (!(Compare-HandoffView $initial $reordered).Rebalance)

Assert-Case 'current-section' ($view.Valid -and $view.Products.Count -eq 3 -and
    $view.Products['S7-A'].Owner -ceq 'Producer' -and $view.Products['S7-C'].Owner -ceq 'Waiting Owner')
$delta = Compare-HandoffView $view (Get-HandoffView $queue 7)
Assert-Case 'unchanged' (!$delta.Reconcile -and !$delta.WorkflowChanged -and !$delta.Tasks.Count)

# An evidence event bypasses the unchanged queue filter. Only the caller acknowledges it.
$record = New-SampleEvent
$record.Successor.State = 'pending'
Assert-Reason 'no-terminal' 'no-positive-release' $record
$record.Successor.State = 'passed-released'
$record.Review.Verified = $false
Assert-Reason 'await-review' 'unreviewed' $record
$record.Review.Verified = $true
$answer = Resolve-QueueHandoff $view $record $ledger
Assert-Case 'changed-release' ($answer.Reason -ceq 'recheck-existing-owner' -and
    $answer.Task -ceq 'S7-C' -and $answer.Owner -ceq 'Waiting Owner' -and
    $answer.Key -cmatch '^[A-F0-9]{64}$' -and $ledger.Count -eq 0)

# The immutable failure record owns the first observation. The helper returns its pin.
$clocks = @{ $failure = $firstUtc }
$originPin = Get-HandoffPin "S7-A|$firstUtc|held-before-command|0"
$elapsed = [datetimeoffset]'2001-01-02T00:01:05Z' - [datetimeoffset]$clocks[$answer.Failure]
Assert-Case 'first-clock' ($originPin -ceq $failure -and $answer.Failure -ceq $failure -and $elapsed.TotalSeconds -eq 125)
[void]$ledger.Add($answer.Key)
Assert-Reason 'acknowledged' 'already-reviewed' $record
$restored = [Collections.Generic.HashSet[string]]::new([string[]]@($answer.Key))
Assert-Reason 'restart' 'already-reviewed' $record $view $restored

$activity = '### Stage 7 activity'
$shift = $queue.Replace($activity, "2001-01-02 00:01 UTC · S7-D · Extra READY. Other work.$([char]10)$activity")
Assert-Reason 'unrelated-row' 'already-reviewed' $record (Get-HandoffView $shift 7)
$added = $shift.Replace('23:59 UTC', "00:01 UTC New reservation$([char]10)23:59 UTC")
$changed = Get-HandoffView $added 7
$delta = Compare-HandoffView $view $changed
Assert-Case 'both-sections' ($delta.WorkflowChanged -and $delta.Tasks.Count -eq 1 -and $delta.Tasks[0] -ceq 'S7-D')
Assert-Reason 'reservation' 'authority' $record $changed
$duplicate = $queue.Replace($activity, "2001-01-02 00:02 UTC · S7-B · Other READY. Duplicate.$([char]10)$activity")
$ambiguous = Get-HandoffView $duplicate 7
Assert-Reason 'duplicate-row' 'assignment-or-owner' $record $ambiguous

# An invalid row stays visible for refusal, but only a transition needs another assignment review.
$unready = $queue.Replace('S7-B · Producer READY.', 'S7-B · Producer HELD.')
$unreadyView = Get-HandoffView $unready 7
$absent = Get-HandoffView $queue.Replace('2001-01-02 00:00 UTC · S7-B · Producer READY. Authorized continuation.', '') 7
$stableInvalid = @(
    Compare-HandoffView $ambiguous (Get-HandoffView $duplicate 7)
    Compare-HandoffView $unreadyView (Get-HandoffView $unready 7)
)
$transitions = @(
    Compare-HandoffView $absent $unreadyView
    Compare-HandoffView $unreadyView $absent
    Compare-HandoffView $view $ambiguous
    Compare-HandoffView $ambiguous $view
)
Assert-Case 'unchanged-invalid' ($ambiguous.Products.ContainsKey('S7-B') -and $null -eq $ambiguous.Products['S7-B'] -and
    $unreadyView.Products.ContainsKey('S7-B') -and $null -eq $unreadyView.Products['S7-B'] -and
    !$absent.Products.ContainsKey('S7-B') -and
    $stableInvalid.Where({ !$_.Reconcile -and !$_.Rebalance -and !$_.Tasks.Count }).Count -eq 2 -and
    $transitions.Where({
        !$_.Reconcile -and $_.Rebalance -and $_.Tasks.Count -eq 1 -and $_.Tasks[0] -ceq 'S7-B'
    }).Count -eq 4)

Assert-Reason 'unknown-stage' 'incomplete-view' $record (Get-HandoffView $queue 9)
Assert-Reason 'missing-ledger' 'incomplete-view' $record $view $null

# Exercise holds before duplicate suppression, even with a prior acknowledgement.
function Test-ChangedFact($Name, $Field, $Value, $Reason) {
    $sample = New-SampleEvent
    $path = $Field.Split('.')
    if ($path.Count -eq 1) { $sample[$Field] = $Value }
    else { $sample[$path[0]][$path[1]] = $Value }
    Assert-Reason $Name $Reason $sample
}
Test-ChangedFact 'original-failed' 'Original.State' 'failed' 'retain-failure'
Test-ChangedFact 'already-invoked' 'Original.Invoked' 1 'retain-failure'
Test-ChangedFact 'unknown-invocation' 'Original.Invoked' $null 'retain-failure'
Test-ChangedFact 'clock-replaced' 'Review.Failure' $other 'unreviewed'
Test-ChangedFact 'implicit-authority' 'Authority.Explicit' $false 'authority'
Test-ChangedFact 'wrong-successor' 'Authority.To' 'S7-D' 'authority'
Test-ChangedFact 'wrong-owner' 'Waiter.Owner' 'Other' 'assignment-or-owner'
Test-ChangedFact 'changed-scope' 'Successor.Scope' $other 'scope'
Test-ChangedFact 'changed-inputs' 'Waiter.Inputs' $other 'scope'
Test-ChangedFact 'missing-pickup' 'Successor.Pickup' '' 'pickup-or-duplicate'
Test-ChangedFact 'duplicate-delivery' 'Waiter.DeliveryState' 'twice' 'pickup-or-duplicate'
Test-ChangedFact 'failed-release' 'Successor.State' 'failed-released' 'no-positive-release'
Test-ChangedFact 'wrong-receipt' 'Review.Receipt' $other 'unreviewed'
Test-ChangedFact 'missing-review' 'Review' $null 'missing-evidence'
Test-ChangedFact 'not-exact' 'Successor.Exact' $false 'no-positive-release'
Test-ChangedFact 'other-gate' 'OtherGates' 'pending' 'other-prerequisites'
Test-ChangedFact 'busy' 'Claim' 'busy' 'claimed-or-unknown'
Test-ChangedFact 'paused' 'Control' 'paused' 'stop'
Test-ChangedFact 'denied' 'Control' 'denied' 'stop'
Test-ChangedFact 'running' 'Waiter.State' 'running' 'owner-not-waiting'
Test-ChangedFact 'complete' 'Waiter.State' 'complete' 'owner-not-waiting'

# Look in the current stage's reservations, even below a short queue preview.
# The caller independently verifies the full row and owner record before lookup.
$row = '2001-01-02 00:02 UTC · MAIN P42 SOURCE RELEASED. Z8 terminal 00:01:00Z rc=1 launcher.'
$proof = @{
    Stage = 7; Generation = 'P42'; Producer = 'S7-Z8'
    RowPin = Get-HandoffPin $row; RecordPin = Get-HandoffPin 'Synthetic terminal record'
    Terminal = $true; LastConsumer = $true; Released = $true
    LauncherExit = 1; ProductVerdict = 'failed'
}
$lf = [char]10
$marker = '23:59 UTC Original reservation'
$moved = $queue.Replace($marker, ("00:00 UTC Other reservation$lf" * 30) + $row)
$source = Get-HandoffView $moved 7
$result = Find-HandoffSourceRelease $source 7 P42 S7-Z8 $proof
Assert-Case 'source-moved' ($result.State -ceq 'release-recorded' -and $result.Row -ceq $row -and
    $result.Pin -ceq $proof.RowPin -and $result.ProductVerdict -ceq 'failed')

function Assert-Reconcile($Name, $Reason, $Snapshot = $source, $Evidence = $proof,
                          $Stage = 7, $Generation = 'P42', $Producer = 'S7-Z8') {
    $result = Find-HandoffSourceRelease $Snapshot $Stage $Generation $Producer $Evidence
    Assert-Case $Name ($result.State -ceq 'reconcile' -and $result.Reason -ceq $Reason)
}
$display = $queue.Replace($marker, "$marker$lf### Current handoff$lf$row")
$history = "$queue$lf### Stage 7 workflow reservations$lf$row"
Assert-Reconcile 'source-display' 'missing' (Get-HandoffView $display 7)
Assert-Reconcile 'source-history' 'missing' (Get-HandoffView $history 7)
Assert-Reconcile 'source-stage' 'section' -Stage 6 -Producer S6-Z8
Assert-Reconcile 'source-generation' 'missing' -Generation P4
Assert-Reconcile 'source-duplicate' 'ambiguous-or-held' (Get-HandoffView $moved.Replace($row, "$row$lf$row") 7)
$held = $moved.Replace($row, "$row${lf}MAIN P42 SOURCE HELD.")
Assert-Reconcile 'source-held' 'ambiguous-or-held' (Get-HandoffView $held 7)
$wrongOwner = $proof.Clone()
$wrongOwner.Producer = 'S7-Z9'
Assert-Reconcile 'source-owner' 'terminal-evidence' -Producer S7-Z9 -Evidence $wrongOwner
Assert-Reconcile 'source-row' 'terminal-evidence' (Get-HandoffView $moved.Replace('00:02 UTC','00:03 UTC') 7)
Assert-Reconcile 'source-terminal' 'terminal-evidence' -Evidence $null
$pending = $proof.Clone()
$pending.Released = $false
Assert-Reconcile 'source-unreleased' 'terminal-evidence' -Evidence $pending

if ($passed.Count -ne $expected.Count) {
    throw "Missing cases $($expected.Where({ !$passed.Contains($_) }) -join ', ')"
}
"Queue handoff PASS $($passed.Count)/$($expected.Count) synthetic controls"
