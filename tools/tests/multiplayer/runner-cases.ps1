#Requires -Version 7.2
# The legacy command requires the complete, ordered set of original targets.
$ErrorActionPreference = 'Stop'
$fixtures = [ordered]@{
    graph = @{ File = 'graph-cases.ps1' }
    compare = @{ File = 'compare-cases.ps1' }
    observations = @{ File = 'observations.ps1' }
    trace = @{ File = 'trace-cases.ps1' }
    performance = @{ File = 'performance-cases.ps1' }
    impairment = @{ File = 'impairment-cases.ps1' }
    pins = @{ File = 'pins-cases.ps1' }
    rejoin = @{ File = 'rejoin-cases.ps1' }
}
$result = $null
& "$PSScriptRoot/../suites/launch-fixtures/run.ps1" -LegacyOutput | ForEach-Object {
    if ($_ -is [string]) { $_ }
    elseif ($null -eq $result) { $result = $_ }
    else { throw 'Unexpected additional offline fixture verdict.' }
}
if ($result.Suite -cne 'launch-fixtures' -or $result.Scope -cne 'suite' -or $result.Result -cne 'pass' -or
    ($result.Cases.Family -join '|') -cne ($fixtures.Keys -join '|')) { throw 'Offline fixture inventory differs.' }
foreach ($row in $result.Cases) {
    if ($row.Producer -cne $fixtures[$row.Family].File) { throw "Unexpected fixture for $($row.Family)." }
}
"Offline multiplayer fixture suites: $($fixtures.Count)/$($fixtures.Count) passed."
