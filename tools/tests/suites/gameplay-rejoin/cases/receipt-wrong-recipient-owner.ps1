param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReceiptCase @{Id='wrong-recipient-owner';Proof=$receiptConcurrent;Fault='wrong-owner';Reason='Missing complete single-effect motion evidence'}
[pscustomobject]@{Id='receipt-wrong-recipient-owner'}
