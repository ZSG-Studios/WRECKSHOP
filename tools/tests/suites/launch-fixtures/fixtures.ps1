# Collect each producer in its own script scope. Neither a zero outer exit
# nor a later fixture may erase a child error or a nonzero native status.
function Invoke-FixtureProducer([string] $File, [Collections.Generic.List[object]] $Observed) {
    if (!(Test-Path -LiteralPath $File -PathType Leaf)) { throw "Missing fixture $File." }
    $priorExit = Get-Variable LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue
    if ($null -ne $priorExit) { $priorValue = $priorExit.Value }
    try {
        $global:LASTEXITCODE = 0
        & $File 2>&1 | ForEach-Object { $Observed.Add($_) }
        $fixtureExit = $global:LASTEXITCODE
    } finally {
        if ($null -eq $priorExit) {
            Remove-Variable LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue
        } else {
            $global:LASTEXITCODE = $priorValue
        }
    }
    $fixtureErrors = @($Observed | Where-Object { $_ -is [Management.Automation.ErrorRecord] })
    if ($fixtureErrors.Count -or $fixtureExit -ne 0) {
        throw "Fixture emitted $($fixtureErrors.Count) errors and exit code $fixtureExit."
    }
}

function Confirm-FixtureRows([string] $Suite, [string[]] $Expected, [object[]] $Actual) {
    if ($Expected.Count -ne $Actual.Count) {
        throw "$Suite expected $($Expected.Count) rows, observed $($Actual.Count)."
    }
    for ($index = 0; $index -lt $Expected.Count; $index++) {
        $row = $Actual[$index]
        $wanted = $Expected[$index]
        $matchesExpected = $row -is [string] -and $row -ceq $wanted
        if ($wanted.Contains('<SHA256>')) {
            $pattern = '\A' + [regex]::Escape($wanted).Replace('<SHA256>', '[A-F0-9]{64}') + '\z'
            $matchesExpected = $row -is [string] -and $row -cmatch $pattern
        }
        if (!$matchesExpected) {
            throw "$Suite row $($index + 1) expected [$wanted], observed [$row]."
        }
    }
}

function Confirm-StructuredFixture([string] $Suite, [hashtable] $Fixture, [Collections.Generic.List[object]] $Observed) {
    if (!$observed.Count -or $observed[0] -isnot [pscustomobject] -or
        $observed[0].Result -isnot [string] -or
        $observed[0].Result -cne 'pass') {
        throw "$suite did not publish a passing structured result in the first row."
    }
    Confirm-FixtureRows "$suite positive" $fixture.Positive $observed[0].Positive
    Confirm-FixtureRows "$suite negative" $fixture.Negative $observed[0].Negative
    $followup = $observed.GetRange(1, $observed.Count - 1).ToArray()
    Confirm-FixtureRows "$suite follow-up" ($fixture['FollowupRows'] ?? @()) $followup
    foreach ($case in ($fixture.Positive + $fixture.Negative)) { "PASS $suite/$case" }
    foreach ($row in $followup) { "PASS $suite/$($row -creplace '\APASS:? ', '')" }
}

function Confirm-SummaryFixture([string] $Suite, [hashtable] $Fixture, [Collections.Generic.List[object]] $Observed) {
    if (!$observed.Count -or $observed[0] -isnot [string] -or $observed[0] -cnotmatch $fixture.Summary) {
        throw "$suite did not publish its expected completion summary in the first row."
    }
    $followup = $observed.GetRange(1, $observed.Count - 1).ToArray()
    Confirm-FixtureRows "$suite follow-up" ($fixture['FollowupRows'] ?? @()) $followup
    "PASS $suite suite: $($observed[0])"
    foreach ($row in $followup) { "PASS $suite/$($row -creplace '\APASS:? ', '')" }
}
