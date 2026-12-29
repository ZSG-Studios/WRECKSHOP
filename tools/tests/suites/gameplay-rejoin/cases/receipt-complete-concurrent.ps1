param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReceiptCase @{Id='complete-concurrent';Proof=$receiptConcurrent}
[pscustomobject]@{Id='receipt-complete-concurrent'}
