# Only the output root and leaf coordinators are replaced.
. "$PSScriptRoot/../../suite-registry.ps1"
. "$PSScriptRoot/../../suite-dispatch.ps1"
. "$PSScriptRoot/fixtures.ps1"
$fixtureRoot = New-ContractRegistry -CaseRoot $CaseRoot
$recordRoot = Join-Path $CaseRoot 'record'
function New-VerificationRun([string] $Area) {
    if ($Area -cne 'validation') { throw 'Unexpected master output area.' }
    (New-Item -Path $recordRoot -ItemType Directory -ErrorAction Stop).FullName
}
foreach ($name in 'alpha','beta') {
    Copy-Item -LiteralPath "$PSScriptRoot/mock-run.ps1" -Destination "$fixtureRoot/$name/run.ps1" -Force
}
$available = @(Get-RegisteredSuites -Root $fixtureRoot)
$arguments = @{ alpha = @{ ExpectedSuite = 'alpha' }; beta = @{ ExpectedSuite = 'beta' } }
function Read-BatchRecord {
    $initial = Get-Content -LiteralPath "$recordRoot/plan.json" -Raw | ConvertFrom-Json
    $final = Get-Content -LiteralPath "$recordRoot/result.json" -Raw | ConvertFrom-Json
    if ($initial.result -cne 'incomplete' -or $initial.run -cne $final.run -or $final.route -cne 'Batch' -or
        $initial.selections.Count -ne $final.selections.Count -or !$final.finishedUtc) {
        throw 'Missing or unmatched batch records.'
    }
    $final
}
