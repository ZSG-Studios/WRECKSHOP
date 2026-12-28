#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/impairment.ps1"

function Assert-Equal([string] $Actual, [string] $Expected, [string] $Case) {
    if ($Actual -cne $Expected) { throw "$Case expected '$Expected', observed '$Actual'" }
}

function Format-Deliveries($Rows) {
    ($Rows | ForEach-Object { "$($_.EventId)@$($_.DeliveryTick)/$($_.Copy)" }) -join ' '
}

$ids = 'e0','e1','e2','e3','e4'
# Fixed reference vectors from the seed-1 draws calculated before running the model.
$cases = @(
    @{ Id = 'identity'; Options = @{}; Schedule = 'e0@0/0 e1@1/0 e2@2/0 e3@3/0 e4@4/0'; Counts = '5/0/0/0/0/5' }
    @{ Id = 'delay'; Options = @{ LatencyTicks = 3 }; Schedule = 'e0@3/0 e1@4/0 e2@5/0 e3@6/0 e4@7/0'; Counts = '5/0/0/0/0/5' }
    @{ Id = 'loss'; Options = @{ LossPer10000 = 6800 }; Schedule = 'e0@0/0 e1@1/0 e3@3/0 e4@4/0'; Counts = '5/1/0/0/0/4' }
    @{ Id = 'jitter'; Options = @{ JitterTicks = 2 }; Schedule = 'e0@0/0 e1@3/0 e3@3/0 e2@4/0 e4@6/0'; Counts = '5/0/0/0/1/5' }
    @{ Id = 'duplicate'; Options = @{ DuplicatePer10000 = 5000 }; Schedule = 'e0@0/0 e0@1/1 e1@1/0 e1@2/1 e2@2/0 e2@3/1 e3@3/0 e4@4/0'; Counts = '5/0/3/0/0/8' }
    @{ Id = 'reorder'; Options = @{ ReorderPer10000 = 3000; ReorderDelayTicks = 5 }; Schedule = 'e1@1/0 e2@2/0 e3@3/0 e0@5/0 e4@9/0'; Counts = '5/0/0/2/1/5' }
    @{ Id = 'combined'; Options = @{
        LatencyTicks = 2; JitterTicks = 2; ReorderDelayTicks = 5; LossPer10000 = 6800
        DuplicatePer10000 = 5000; ReorderPer10000 = 3000
    }; Schedule = 'e1@5/0 e3@5/0 e1@6/1 e0@7/0 e0@8/1 e4@13/0'; Counts = '5/1/2/2/1/6' }
    @{ Id = 'all-lost'; Options = @{ LossPer10000 = 10000; DuplicatePer10000 = 10000 }; Schedule = ''; Counts = '5/5/0/0/0/0' }
)
foreach ($case in $cases) {
    $options = $case.Options
    $result = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
    Assert-Equal (Format-Deliveries $result.Deliveries) $case.Schedule $case.Id
    $c = $result.Counts
    Assert-Equal "$($c.Inputs)/$($c.Dropped)/$($c.Duplicates)/$($c.ReorderDelays)/$($c.OutOfOrderOriginals)/$($c.Deliveries)" $case.Counts $case.Id
    Assert-Equal ($result.InputIds -join ',') 'e0,e1,e2,e3,e4' $case.Id
    Assert-Equal ($result.Decisions.EventId -join ',') 'e0,e1,e2,e3,e4' $case.Id
    "PASS $($case.Id)"
}

$options = $cases[6].Options
$combined = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
$repeat = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
Assert-Equal ($repeat | ConvertTo-Json -Depth 5 -Compress) ($combined | ConvertTo-Json -Depth 5 -Compress) 'repeat'
$lost = @($combined.Decisions | Where-Object Dropped)
if ($lost.Count -ne 1 -or $lost[0].EventId -cne 'e2' -or $null -ne $lost[0].DeliveryTick -or !$lost[0].DuplicateSelected) {
    throw 'Lost input must retain the drawn duplication decision and have no due delivery'
}
'PASS repeat-and-loss-ledger'

# Consumer-owned fixture. The clock and expected observations are fixed, separate from scheduler totals.
$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$received = [Collections.Generic.List[object]]::new()
$effects = [Collections.Generic.List[string]]::new()
$next = 0
foreach ($tick in 0..13) {
    while ($next -lt $combined.Deliveries.Count -and $combined.Deliveries[$next].DeliveryTick -eq $tick) {
        $entry = $combined.Deliveries[$next]
        $received.Add([pscustomobject]@{ EventId = $entry.EventId; DeliveryTick = $tick; Copy = $entry.Copy })
        if ($seen.Add($entry.EventId)) { $effects.Add($entry.EventId) }
        $next++
    }
}
Assert-Equal (Format-Deliveries $received) $cases[6].Schedule 'consumer delivery'
Assert-Equal ($effects -join ',') 'e1,e3,e0,e4' 'consumer effects'
if ($next -ne $combined.Deliveries.Count -or $seen.Contains('e2')) { throw 'Consumer has pending or lost events' }
'PASS consumer-delivery'

$empty = Invoke-LiveImpairmentModel -EventIds @() -Seed 1
Assert-Equal "$($empty.Decisions.Count)/$($empty.Deliveries.Count)" '0/0' 'empty'
'PASS empty'

$negative = @(
    @{ Id = 'duplicate-input-id'; Options = @{ EventIds = @('e0','e0'); Seed = 1 }; Error = 'Event IDs must be unique opaque synthetic IDs' }
    @{ Id = 'invalid-input-id'; Options = @{ EventIds = @('invalid/id'); Seed = 1 }; Error = 'Event IDs must be unique opaque synthetic IDs' }
    @{ Id = 'invalid-seed'; Options = @{ EventIds = $ids; Seed = 0 }; Parameter = 'Seed' }
    @{ Id = 'invalid-threshold'; Options = @{ EventIds = $ids; Seed = 1; LossPer10000 = 10001 }; Parameter = 'LossPer10000' }
    @{ Id = 'negative-delay'; Options = @{ EventIds = $ids; Seed = 1; LatencyTicks = -1 }; Parameter = 'LatencyTicks' }
)
foreach ($case in $negative) {
    $options = $case.Options
    $observed = $null
    try { $null = Invoke-LiveImpairmentModel @options } catch { $observed = $_ }
    if ($case.Error) {
        if ($observed.Exception.Message -cne $case.Error) { throw "$($case.Id) did not refuse with the expected reason" }
    } elseif ($observed.FullyQualifiedErrorId -cnotlike 'ParameterArgumentValidationError*' -or
        $observed.Exception.ParameterName -cne $case.Parameter) {
        throw "$($case.Id) did not refuse the expected argument"
    }
    "PASS $($case.Id)"
}
