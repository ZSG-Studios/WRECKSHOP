# No live process enumeration. Each case owns its input rows and expected decision.
. "$PSScriptRoot/../../../workflow/process-preflight.ps1"
$projectRoot = 'PROJECT-PRIVATE'
$ownId = 900001
$otherId = 900002
$outside = 'OUTSIDE-PRIVATE'
$commandText = 'COMMAND-PRIVATE'
$foreignRoot = 'project-private'
function New-SyntheticRow([string] $Name, $Path, $Command, [int] $Id = 900002) {
    [pscustomobject]@{ Name=$Name; ExecutablePath=$Path; CommandLine=$Command; ProcessId=$Id }
}

$ordinary = New-SyntheticRow 'cargo.exe' $outside $commandText
$collision = New-SyntheticRow 'rustc.exe' "$foreignRoot-extra\tool" $commandText
$noPath = New-SyntheticRow 'pwsh.exe' $null $commandText
$noCommand = New-SyntheticRow 'xmake.exe' $outside ''
$neither = New-SyntheticRow 'wreckshop-worker.exe' '' $null
$badRow = New-SyntheticRow 'cargo.exe' 1234 $commandText
# Frozen scenario names are deliberately independent of process metadata.

function Confirm-SyntheticInventory([object[]] $Rows, [string] $ExpectedReason, [object] $Complete = $true) {
    $expectedFields = 'phase','status','reason','testOutcome','selected','executed','passed'
    $received = @(Get-ProcessPreflightDecision -Rows $Rows -InventoryComplete $complete -CurrentProcessId $ownId -ProjectRoot $projectRoot)
    if ($received.Count -ne 1 -or $received[0] -isnot [Collections.IDictionary]) { throw "Unexpected result shape" }
    $decision = $received[0]
    if (($decision.Keys -join ',') -cne ($expectedFields -join ',')) { throw "Unexpected field" }
    $expectedState = if ($ExpectedReason -ceq 'none') { 'process-check-clear' } else { 'blocked-before-tests' }
    if ($decision.phase -cne 'process-preflight' -or $decision.status -cne $expectedState -or $decision.reason -cne $ExpectedReason -or
        $decision.testOutcome -cne 'not-run' -or $decision.selected -isnot [int] -or $decision.selected -ne 0 -or
        $decision.executed -isnot [int] -or $decision.executed -ne 0 -or $decision.passed -isnot [int] -or $decision.passed -ne 0) {
        throw "Unexpected verdict"
    }
    $json = $decision | ConvertTo-Json -Compress
    if ($json -match '900001|900002|PRIVATE|\.exe|\.ps1|exception|ProcessId|CommandText') { throw "Ordinary result leaked metadata" }
    # This witness stops at the next admission check, without any execution callback.
    $nextChecks = 0
    if ($decision.status -ceq 'process-check-clear' -and $decision.reason -ceq 'none') { $nextChecks++ }
    if ($nextChecks -ne [int]($ExpectedReason -ceq 'none')) { throw "Invalid admission route" }
    # A blocked inventory must remain distinct from a workload failure.
    if (!$nextChecks) {
        $testFailure = @{phase='test';status='failed';testOutcome='failed';selected=1;executed=1;passed=0}
        if ($decision.phase -ceq $testFailure.phase -or $decision.testOutcome -ceq $testFailure.testOutcome -or
            $decision.executed -ge $testFailure.executed) { throw 'Pre-admission refusal confused with executed failure' }
    }
    $decision
}
