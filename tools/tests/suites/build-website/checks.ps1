# The normal website command runs the three output checks. The registered suite
# also exercises failure recording using a separate empty website fixture.
. "$PSScriptRoot/../build-selection.ps1"
function Get-WebsiteSelection([string] $CaseId) {
    $expected = 'homepage','rust-guide','search-index','missing-lock-receipt'
    $suite = Read-BuildSuite $PSScriptRoot $expected
    $selector = if ($CaseId) { "$($suite.Name)/$CaseId" } else { $suite.Name }
    Resolve-SuiteSelection @($suite) @($selector)
}

function Invoke-WebsiteChecks([string] $Dist, [string[]] $Pages, [string] $OutputRoot, $Selection,
    [hashtable] $Progress, [switch] $Legacy) {
    $results = @(foreach ($entry in $selection.Cases) {
        if ($Legacy -and $entry.Id -ceq 'missing-lock-receipt') { continue }
        try {
            $caseRoot = if ($OutputRoot) {
                (New-Item -Path $OutputRoot -Name $entry.Id -ItemType Directory -ErrorAction Stop).FullName
            }
            $unexpected = @(& $entry.File)
            if (!$? -or $unexpected.Count) { throw 'Unexpected website case output or failed script.' }
            if ($Progress) { $Progress.Observed.Add($entry.Id) }
            [pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' }
        } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
        catch {
            throw "$($selection.Name)/$($entry.Id) [$($entry.File)] $($_.Exception.Message)"
        }
    })
    if ($Legacy) { return [pscustomobject]@{ Cases = $results } }
    $result = [pscustomobject]@{
        Suite = $selection.Name
        Scope = if ($selection.CaseId) { 'case' } else { 'suite' }
        Result = 'pass'
        Cases = $results
    }
    Assert-SuiteResult $selection $result
    $result
}
