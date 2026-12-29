param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReceiptCase @{Id='incomplete-collection';Proof=$receiptCrash;Fault='incomplete';Reason='Collection differs from the completed variant binding'}
[pscustomobject]@{Id='receipt-incomplete-collection'}
