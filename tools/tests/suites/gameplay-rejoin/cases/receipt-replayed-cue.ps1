param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReceiptCase @{Id='replayed-cue';Proof=$receiptCrash;Fault='replayed-cue';Reason='Replacement baseline disagrees or replayed a cue'}
[pscustomobject]@{Id='receipt-replayed-cue'}
