function Read-SimulatorReport([string] $Json, [string] $Command) {
    if (!$Json.EndsWith([char]10)) { throw "Simulator $Command output is missing the final newline." }
    $report = ConvertFrom-Json -InputObject $Json -AsHashtable -NoEnumerate -ErrorAction Stop
    if ($report -isnot [Collections.IDictionary]) { throw "Simulator $Command did not produce one JSON object." }
    $report
}

function Assert-SimulatorRefusal([scriptblock] $Read, [string] $ExpectedError) {
    try { $null = & $Read } catch {
        if ($_.Exception.Message -cne $ExpectedError) { throw }
        return
    }
    throw "Simulator reader accepted a malformed witness. Expected $ExpectedError"
}

function Assert-SimulatorIdentity([Collections.IDictionary] $Identity) {
    if ($Identity.name -isnot [string] -or $Identity.name -cne 'wreckshop-test-simulator' -or $Identity.version -isnot [string] -or $Identity.version -cne '0.1.0' -or
        ($Identity.schemaVersion -isnot [long] -and $Identity.schemaVersion -isnot [int]) -or
        $Identity.schemaVersion -ne 1) {
        throw 'Simulator identity or configuration schema differs from the reviewed fixture.'
    }
}

function Assert-SimulatorRows([object[]] $Observed, [object[]] $Expected, [string] $Label) {
    if ($Observed.Count -ne $Expected.Count) { throw "$Label count differs from QA4." }
    for ($i = 0; $i -lt $Expected.Count; $i++) {
        $actual = $Observed[$i]
        $expectedRow = $Expected[$i]
        if ($actual -isnot [Collections.IDictionary] -or $actual.Count -ne $expectedRow.Count) {
            throw "$Label row $i has a different shape."
        }
        foreach ($key in $expectedRow.Keys) {
            $value = $actual[$key]
            $wanted = $expectedRow[$key]
            if ($key -cnotin $actual.Keys -or (($null -eq $value) -ne ($null -eq $wanted)) -or
                ($wanted -is [string] -and ($value -isnot [string] -or $value -cne $wanted)) -or
                ($wanted -is [bool] -and ($value -isnot [bool] -or $value -ne $wanted)) -or
                ($wanted -is [int] -and (($value -isnot [int] -and $value -isnot [long]) -or $value -ne $wanted))) {
                throw "$Label row $i field $key differs from QA4."
            }
        }
    }
}

function Assert-SimulatorWitness([Collections.IDictionary] $Witness, [Collections.IDictionary] $Oracle,
    [ValidateSet('baseline','seeded')][string] $Profile) {
    Assert-SimulatorIdentity $Witness
    if ($Witness.Count -ne 5 -or $Witness.baseline -isnot [Collections.IDictionary] -or
        $Witness.seeded -isnot [Collections.IDictionary]) { throw 'Simulator must witness both profiles.' }
    if (($Oracle.EventIds -join ',') -cne 'e0,e1,e2,e3,e4' -or ($Oracle.Dropped -join ',') -cne 'e2') {
        throw 'The QA4 fixture must retain its five distinct IDs and seeded drop.'
    }
    $report = $Witness[$profile]
    if ($report.Count -ne 5 -or $report.tickRateHz -ne 60 -or
        ($report.tickRateHz -isnot [int] -and $report.tickRateHz -isnot [long])) {
        throw "$profile must use the logical QA4 tick rate and exact report shape."
    }
    $config = @{ seed = $Oracle.Policy.Seed }
    foreach ($key in 'LatencyTicks','JitterTicks','ReorderDelayTicks','LossPer10000','DuplicatePer10000','ReorderPer10000') {
        $field = $key.Substring(0,1).ToLowerInvariant() + $key.Substring(1)
        $config[$field] = if ($profile -ceq 'seeded') { $Oracle.Policy[$key] } else { 0 }
    }
    if ($report.config -isnot [Collections.IDictionary]) { throw "$profile config must be one object." }
    Assert-SimulatorRows @($report.config) @($config) "$profile config"
    if ($report.inputs -isnot [array] -or $report.inputs.Count -ne $Oracle.EventIds.Count) {
        throw "$profile input ID count differs from QA4."
    }
    for ($i = 0; $i -lt $report.inputs.Count; $i++) {
        if (($report.inputs[$i] -isnot [int] -and $report.inputs[$i] -isnot [long]) -or $report.inputs[$i] -ne $i) {
            throw "$profile input IDs differ from QA4."
        }
    }
    $deliveries = if ($profile -ceq 'baseline') {
        @(for ($i = 0; $i -lt $Oracle.EventIds.Count; $i++) {
            @{ deliveryTick = $i; eventId = $i; sourceTick = $i; copy = 0 }
        })
    } else {
        @($Oracle.Deliveries | ForEach-Object {
            @{ deliveryTick = $_.DeliveryTick; eventId = [array]::IndexOf($Oracle.EventIds, $_.EventId)
                sourceTick = $_.SourceTick; copy = $_.Copy }
        })
    }
    # Independent QA4 jitter/reorder cases and the combined loss ledger.
    $expectedJitter = if ($profile -ceq 'seeded') { @(0,2,2,0,2) } else { @(0,0,0,0,0) }
    $reordered = if ($profile -ceq 'seeded') { @(0,4) } else { @() }
    $decisions = @(for ($i = 0; $i -lt $Oracle.EventIds.Count; $i++) {
        $original = $deliveries | Where-Object { $_.eventId -eq $i -and $_.copy -eq 0 }
        $copy = @($deliveries | Where-Object { $_.eventId -eq $i -and $_.copy -eq 1 }).Count -eq 1
        $drop = $profile -ceq 'seeded' -and $Oracle.EventIds[$i] -cin $Oracle.Dropped
        @{ eventId = $i; sourceTick = $i; dropped = $drop
            jitterTicks = $expectedJitter[$i]; duplicateSelected = ($copy -or $drop)
            reorderSelected = ($i -in $reordered)
            reorderDelayTicks = $(if ($i -in $reordered) { $Oracle.Policy.ReorderDelayTicks } else { 0 })
            deliveryTick = $(if ($original) { $original.deliveryTick } else { $null }) }
    })
    if ($report.decisions -isnot [array] -or $report.deliveries -isnot [array]) {
        throw "$profile requires decision and delivery arrays."
    }
    Assert-SimulatorRows $report.decisions $decisions "$profile decisions"
    Assert-SimulatorRows $report.deliveries $deliveries "$profile deliveries"
}
