#Requires -Version 7.2
# Synthetic experience-test schedule. Time is an integer logical tick, never wall time.
function Invoke-LiveImpairmentModel {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]] $EventIds,
        [Parameter(Mandatory)][ValidateRange(1,2147483646)][int] $Seed,
        [ValidateRange(0,1000000)][int] $LatencyTicks = 0,
        [ValidateRange(0,1000000)][int] $JitterTicks = 0,
        [ValidateRange(0,1000000)][int] $ReorderDelayTicks = 0,
        [ValidateRange(0,10000)][int] $LossPer10000 = 0,
        [ValidateRange(0,10000)][int] $DuplicatePer10000 = 0,
        [ValidateRange(0,10000)][int] $ReorderPer10000 = 0
    )

    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($id in $EventIds) {
        if ($id -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z' -or !$seen.Add($id)) {
            throw 'Event IDs must be unique opaque synthetic IDs'
        }
    }

    $decisions = [Collections.Generic.List[object]]::new()
    $queued = [Collections.Generic.List[object]]::new()
    $dropped = $duplicates = $reorderDelays = 0
    [long] $state = $Seed
    for ($sourceTick = 0; $sourceTick -lt $EventIds.Count; $sourceTick++) {
        $id = $EventIds[$sourceTick]
        # Park–Miller sequence with an explicit draw order, stable across PowerShell versions.
        $state = ($state * 48271) % 2147483647
        $lost = ($state % 10000) -lt $LossPer10000
        $state = ($state * 48271) % 2147483647
        $jitter = $state % ($JitterTicks + 1)
        $state = ($state * 48271) % 2147483647
        $duplicate = ($state % 10000) -lt $DuplicatePer10000
        $state = ($state * 48271) % 2147483647
        $reorder = ($state % 10000) -lt $ReorderPer10000
        $extraDelay = if ($reorder) { $ReorderDelayTicks } else { 0 }
        $due = [long]$sourceTick + $LatencyTicks + $jitter + $extraDelay
        $decisions.Add([pscustomobject]@{
            EventId = $id; SourceTick = $sourceTick; Dropped = $lost
            JitterTicks = $jitter; DuplicateSelected = $duplicate; ReorderSelected = $reorder
            ReorderDelayTicks = $extraDelay; DeliveryTick = if (!$lost) { $due } else { $null }
        })
        if ($lost) {
            $dropped++
            continue
        }
        $queued.Add([pscustomobject]@{ EventId = $id; SourceTick = $sourceTick; DeliveryTick = $due; Copy = 0 })
        if ($extraDelay) { $reorderDelays++ }
        if ($duplicate) {
            $queued.Add([pscustomobject]@{ EventId = $id; SourceTick = $sourceTick; DeliveryTick = $due + 1; Copy = 1 })
            $duplicates++
        }
    }

    $deliveries = @($queued | Sort-Object DeliveryTick, SourceTick, Copy)
    $maxSourceTick = -1
    $outOfOrder = 0
    foreach ($item in $deliveries) {
        if ($item.Copy -ne 0) { continue }
        if ($item.SourceTick -lt $maxSourceTick) { $outOfOrder++ }
        else { $maxSourceTick = $item.SourceTick }
    }

    [pscustomobject]@{
        SchemaVersion = 1; Seed = $Seed; InputIds = @($EventIds)
        Policy = [pscustomobject]@{
            LatencyTicks = $LatencyTicks; JitterTicks = $JitterTicks; ReorderDelayTicks = $ReorderDelayTicks
            LossPer10000 = $LossPer10000; DuplicatePer10000 = $DuplicatePer10000; ReorderPer10000 = $ReorderPer10000
        }
        Decisions = $decisions.ToArray(); Deliveries = $deliveries
        Counts = [pscustomobject]@{
            Inputs = $EventIds.Count; Dropped = $dropped; Duplicates = $duplicates
            ReorderDelays = $reorderDelays; OutOfOrderOriginals = $outOfOrder; Deliveries = $deliveries.Count
        }
    }
}
