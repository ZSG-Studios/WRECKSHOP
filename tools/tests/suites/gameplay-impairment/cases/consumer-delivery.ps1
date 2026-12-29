param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = Get-CombinedImpairmentOptions
$combined = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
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
Assert-Equal (Format-Deliveries $received) 'e1@5/0 e3@5/0 e1@6/1 e0@7/0 e0@8/1 e4@13/0' 'consumer delivery'
Assert-Equal ($effects -join ',') 'e1,e3,e0,e4' 'consumer effects'
if ($next -ne $combined.Deliveries.Count -or $seen.Contains('e2')) { throw 'Consumer has pending or lost events' }
'consumer-delivery'
