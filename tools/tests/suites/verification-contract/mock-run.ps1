param([string] $CaseId, [hashtable] $Inputs)
$suite = Read-RegisteredSuite $PSScriptRoot
if ($Inputs.ExpectedSuite -cne $suite.Name) { throw 'Wrong suite arguments.' }
if ($Inputs.VisitFile) { Add-Content -LiteralPath $Inputs.VisitFile -Value $suite.Name }
if ($Inputs.CancelPath) { Set-Content -LiteralPath $Inputs.CancelPath -Value 'Cancel before next entry' }
if ($Inputs.Fail) { throw 'Synthetic coordinator refusal.' }
if ($Inputs.Change) { Add-Content -LiteralPath $suite.Cases[0].File -Value '# modified' }
if ($Inputs.ChangePrior) { Add-Content -LiteralPath "$PSScriptRoot/../alpha/cases/first.ps1" -Value '# changed by next fixture' }
if ($Inputs.Missing) { return }
$verdict = [pscustomobject]@{
    Suite = $suite.Name
    Scope = if ($PSBoundParameters.ContainsKey('CaseId')) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = @(foreach ($entry in $suite.Cases) {
        if ($CaseId -and $entry.Id -cne $CaseId) { continue }
        [pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' }
    })
}
$verdict
if ($Inputs.Duplicate) { $verdict }
if ($Inputs.Nonzero) { exit 7 }
