param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReceiptCase @{Id='wrong-normalized-run';Proof=$receiptConcurrent;Fault='wrong-run';Reason='Independent observations differ from the completed variant binding'}
[pscustomobject]@{Id='receipt-wrong-normalized-run'}
