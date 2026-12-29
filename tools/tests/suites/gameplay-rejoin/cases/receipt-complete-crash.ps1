param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReceiptCase @{Id='complete-crash';Proof=$receiptCrash}
[pscustomobject]@{Id='receipt-complete-crash'}
