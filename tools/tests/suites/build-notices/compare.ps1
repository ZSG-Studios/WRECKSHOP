#Requires -Version 7.2
param([string] $CaseId)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../build-selection.ps1"
$expected = 'rust-list','rust-texts','website-list','upstream-revisions','tool-versions','website-bundle','literal-cache-home'
$suite = Read-BuildSuite $PSScriptRoot $expected
$selector = if ($CaseId) { "$($suite.Name)/$CaseId" } else { $suite.Name }
$selection = Resolve-SuiteSelection @($suite) @($selector)
$progress = if ($PassThru) { Get-BuildProgress $selection.Root $selection.CaseId }
function Compare-NoticeText([string] $Name, [string] $Have, [string] $Want) {
    if ($Have -ceq $Want) { return }
    Compare-Object ($Have -split "`n") ($Want -split "`n") -CaseSensitive |
        Select-Object -First 20 |
        ForEach-Object { Write-Host "$Name $($_.SideIndicator) $($_.InputObject)" }
    $Name
}

$toolsDirectory = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
$stale = @()
$mismatches = @()
$failed = @()
$completed = @(foreach ($entry in $selection.Cases) {
    $identity = "$($suite.Name)/$($entry.Id) [$($entry.File)]"
    try {
        $findings = @(& $entry.File)
        if (!$?) { throw 'Notice comparison exited unsuccessfully.' }
        if ($findings.Count) {
            $failed += $identity
            if ($entry.Id -cin 'rust-list','rust-texts','website-list') { $stale += $findings }
            else { $mismatches += $findings }
            continue
        }
        if ($progress) { $progress.Observed.Add($entry.Id) }
        [pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' }
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
    catch { throw "$identity $($_.Exception.Message)" }
})
$mismatches | ForEach-Object { Write-Host $_ }
if ($stale) { Write-Host "Out of date: $(($stale | Select-Object -Unique) -join ', '). Run tools/notices.ps1." }
if ($mismatches) { Write-Host 'Correct the revisions and versions in THIRD-PARTY-NOTICES.md by hand.' }
if ($failed) { throw "Notice comparisons failed: $($failed -join ', ')" }
$result = [pscustomobject]@{
    Suite = $selection.Name
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = $completed
}
Assert-SuiteResult $selection $result
if ($CaseId) { Write-Host "Verified $selector." }
else { Write-Host "Notices match the lockfiles and pins ($($packages.Count) Rust packages)." }
$result
