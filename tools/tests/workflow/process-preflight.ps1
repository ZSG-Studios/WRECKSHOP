#Requires -Version 7.2
# Synthetic process rows only. No inventory, caller runner or workload is used.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../workflow/process-preflight.ps1"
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
$cases = @(
    @{key='no-path';want='missing-ExecutablePath';rows=@($noPath)}
    @{key='no-command';want='missing-CommandLine';rows=@($noCommand)}
    @{key='neither';want='missing-both';rows=@($neither)}
    @{key='omitted-path';want='missing-ExecutablePath';rows=@([pscustomobject]@{ProcessId=$otherId;Name='cargo.exe';CommandLine=$foreignRoot})}
    @{key='omitted-command';want='missing-CommandLine';rows=@([pscustomobject]@{ProcessId=$otherId;Name='powershell.exe';ExecutablePath=$outside})}
    @{key='inventory-failed';want='inventory-error';rows=@();incomplete=$true}
    @{key='inventory-partial';want='inventory-error';rows=@($ordinary,$noCommand);incomplete=$true}
    @{key='inventory-null';want='inventory-error';rows=$null}
    @{key='inventory-row-error';want='inventory-error';rows=@($badRow)}
    @{key='native-prefix';want='conflict';rows=@($collision)}
    @{key='native-command';want='conflict';rows=@((New-SyntheticRow 'CARGO.EXE' $outside "$commandText $foreignRoot"))}
    @{key='native-third';want='conflict';rows=@((New-SyntheticRow 'xmake.exe' "$projectRoot\fake" $commandText))}
    @{key='native-fourth';want='conflict';rows=@((New-SyntheticRow 'wreckshop.exe' $outside "$commandText $projectRoot"))}
    @{key='native-fifth';want='conflict';rows=@((New-SyntheticRow 'wreckshop-worker.exe' "$projectRoot\fake" $commandText))}
    @{key='shell-forward';want='conflict';rows=@((New-SyntheticRow 'pwsh.exe' $outside "$foreignRoot/tools/xmake.ps1"))}
    @{key='shell-backslash';want='conflict';rows=@((New-SyntheticRow 'powershell.exe' $outside "$foreignRoot\tools\cargo.ps1"))}
    @{key='shell-mixed-case';want='conflict';rows=@((New-SyntheticRow 'PWSH.EXE' $outside "$foreignRoot/TOOLS/WRECKSHOP.PS1"))}
    @{key='conflict-then-incomplete';want='missing-CommandLine';rows=@($collision,$noCommand)}
    @{key='first-incomplete';want='missing-ExecutablePath';rows=@($noPath,$noCommand)}
    @{key='later-conflict';want='conflict';rows=@($ordinary,$collision,$ordinary)}
    @{key='self-excluded';want='none';rows=@((New-SyntheticRow 'pwsh.exe' $null $null $ownId))}
    @{key='name-excluded';want='none';rows=@((New-SyntheticRow 'unrelated.exe' $null $null))}
    @{key='shell-root-only';want='none';rows=@((New-SyntheticRow 'pwsh.exe' "$projectRoot\tool" "$commandText $projectRoot"))}
    @{key='shell-script-only';want='none';rows=@((New-SyntheticRow 'powershell.exe' $outside "$outside/tools/xmake.ps1"))}
    @{key='outside-native';want='none';rows=@($ordinary)}
    @{key='complete-empty';want='none';rows=@()}
)
if ($cases.Count -ne 26 -or @($cases.key | Sort-Object -Unique).Count -ne 26) { throw 'Case selection changed' }
$expectedFields = 'phase','status','reason','testOutcome','selected','executed','passed'
$results = [Collections.Generic.List[object]]::new()
foreach ($case in $cases) {
    $received = @(Get-ProcessPreflightDecision -Rows $case.rows -InventoryComplete (!$case.incomplete) -CurrentProcessId $ownId -ProjectRoot $projectRoot)
    if ($received.Count -ne 1 -or $received[0] -isnot [Collections.IDictionary]) { throw "Unexpected result shape for $($case.key)" }
    $decision = $received[0]
    if (($decision.Keys -join ',') -cne ($expectedFields -join ',')) { throw "Unexpected field for $($case.key)" }
    $expectedState = if ($case.want -ceq 'none') { 'process-check-clear' } else { 'blocked-before-tests' }
    if ($decision.phase -cne 'process-preflight' -or $decision.status -cne $expectedState -or $decision.reason -cne $case.want -or
        $decision.testOutcome -cne 'not-run' -or $decision.selected -isnot [int] -or $decision.selected -ne 0 -or
        $decision.executed -isnot [int] -or $decision.executed -ne 0 -or $decision.passed -isnot [int] -or $decision.passed -ne 0) {
        throw "Unexpected verdict for $($case.key)"
    }
    $json = $decision | ConvertTo-Json -Compress
    if ($json -match '900001|900002|PRIVATE|\.exe|\.ps1|exception|ProcessId|CommandText') { throw "Ordinary result leaked metadata for $($case.key)" }
    # This witness stops at the next admission check, without any execution callback.
    $nextChecks = 0
    if ($decision.status -ceq 'process-check-clear' -and $decision.reason -ceq 'none') { $nextChecks++ }
    if ($nextChecks -ne [int]($case.want -ceq 'none')) { throw "Invalid admission route for $($case.key)" }
    $results.Add([ordered]@{case=$case.key;matched=$true;nextChecks=$nextChecks;decision=$decision})
}
# Static counterexample only. A test failure has an execution and a different phase.
$testFailure = [ordered]@{phase='test';status='failed';testOutcome='failed';selected=1;executed=1;passed=0}
$blocked = @($results | Where-Object { $_.decision.status -ceq 'blocked-before-tests' })
if ($blocked.Count -ne 20) { throw 'Unexpected blocked-case count' }
foreach ($sample in $blocked) {
    if ($sample.nextChecks -ne 0 -or $sample.decision.phase -ceq $testFailure.phase -or
        $sample.decision.testOutcome -ceq $testFailure.testOutcome -or $sample.decision.executed -ge $testFailure.executed) {
        throw 'Pre-admission refusal confused with executed failure'
    }
}
"Process preflight PASS $($results.Count) synthetic decisions, $($blocked.Count) blocked, $($results.Count-$blocked.Count) clear for further checks, zero workload calls."
