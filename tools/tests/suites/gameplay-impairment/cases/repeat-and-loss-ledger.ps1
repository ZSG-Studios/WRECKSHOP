param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = Get-CombinedImpairmentOptions
$combined = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
$repeat = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
Assert-Equal ($repeat | ConvertTo-Json -Depth 5 -Compress) ($combined | ConvertTo-Json -Depth 5 -Compress) 'repeat'
$lost = @($combined.Decisions | Where-Object Dropped)
if ($lost.Count -ne 1 -or $lost[0].EventId -cne 'e2' -or $null -ne $lost[0].DeliveryTick -or !$lost[0].DuplicateSelected) {
    throw 'Lost input must retain the drawn duplication decision and have no due delivery'
}
'repeat-and-loss-ledger'
