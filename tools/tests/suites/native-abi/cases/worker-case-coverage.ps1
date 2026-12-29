param([hashtable] $State)

# Never substitute a similarly named control or another crate's test.
$read = Read-CargoTests $State.TestLines
$witnesses = @(for ($i = 0; $i -lt $read.Blocks.Count; $i++) {
    if ($i -lt $read.Binaries.Count -and $read.Binaries[$i] -cin $State.Own.UnitTests.Keys) {
        $read.Blocks[$i].Tests
    }
})
$attempted = @($witnesses | Where-Object Status -cne 'ignored' | ForEach-Object { Get-TestCase $_.Name } | Select-Object -Unique)
$covered = @($witnesses | Where-Object Status -ceq 'ok' | ForEach-Object { Get-TestCase $_.Name } | Select-Object -Unique)
Compare-Cases $State.WorkerIds $covered
$State.WorkerExecuted = $attempted.Count
$State.WorkerPassed = @($State.WorkerIds | Where-Object { $_ -cin $covered }).Count
