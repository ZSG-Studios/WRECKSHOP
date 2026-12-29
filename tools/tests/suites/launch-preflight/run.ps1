#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
if ($Inputs.Count) { throw 'launch-preflight does not take external inputs' }
. "$PSScriptRoot/../../suite-registry.ps1"
$manifest = Read-RegisteredSuite $PSScriptRoot
$expected = @(
    'missing-executable-path','missing-command-line','missing-path-and-command','omitted-path'
    'omitted-command','inventory-failed','inventory-partial','inventory-null'
    'nontext-executable-path','native-prefix','native-command','project-xmake-image'
    'project-game-command','project-worker-image','shell-forward','shell-backslash'
    'shell-mixed-case','conflict-then-incomplete','first-incomplete','later-conflict'
    'self-excluded','name-excluded','shell-root-only','shell-script-only'
    'outside-native','complete-empty','text-completion','blank-path'
    'blank-command','nontext-command','mistyped-self','omitted-map-fields'
    'incompatible-client-image'
)
if ($manifest.Name -cne 'launch-preflight' -or $manifest.Cases.Count -ne 33 -or
    ($manifest.Cases.Id -join '|') -cne ($expected -join '|')) { throw 'launch-preflight inventory differs from the expected cases' }
$single = $PSBoundParameters.ContainsKey('CaseId')
if ($single -and $CaseId -cnotin $expected) { throw "Unknown launch-preflight case '$CaseId'" }
$rows = [Collections.Generic.List[object]]::new()

Set-StrictMode -Version 3.0
. "$PSScriptRoot/fixtures.ps1"
$blocked = 0
foreach ($case in $manifest.Cases) {
    if ($single -and $case.Id -cne $CaseId) { continue }
    $file = $case.File
    try {
        if ($file -cne (Join-Path $PSScriptRoot "cases/$($case.Id).ps1")) { throw 'Wrong case file' }
        $answers = @(& $file)
        if (!$?) { throw 'Preflight case exited unsuccessfully.' }
        if ($answers.Count -ne 1 -or $answers[0] -isnot [Collections.IDictionary]) { throw 'Missing decision or extra case output' }
        if ($answers[0].status -ceq 'blocked-before-tests') { $blocked++ }
        $rows.Add([pscustomobject]@{Id=$case.Id; File=$file; Result='pass'; Decision=$answers[0]})
    } catch { throw "launch-preflight/$($case.Id) [$file] $($_.Exception.Message)" }
}
if (!$single -and ($rows.Count -ne 33 -or $blocked -ne 27)) { throw 'launch-preflight expected 33 decisions and 27 refusals' }
[pscustomobject]@{
    Suite='launch-preflight'; Scope=if ($single) { 'case' } else { 'suite' }
    Result='pass'; Cases=$rows.ToArray(); Blocked=$blocked
}
