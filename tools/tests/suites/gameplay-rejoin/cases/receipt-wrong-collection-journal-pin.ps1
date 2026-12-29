param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReceiptCase @{Id='wrong-collection-journal-pin';Proof=$receiptCrash;Fault='wrong-receipt-journal';Reason='Terminal journal differs from the collection digest'}
[pscustomobject]@{Id='receipt-wrong-collection-journal-pin'}
