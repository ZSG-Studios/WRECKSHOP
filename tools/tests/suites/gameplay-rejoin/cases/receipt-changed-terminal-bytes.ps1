param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReceiptCase @{Id='changed-terminal-bytes';Proof=$receiptConcurrent;Fault='tampered-journal';Reason='terminal journal bytes differ from the reviewed digest'}
[pscustomobject]@{Id='receipt-changed-terminal-bytes'}
