$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$originalBytes=New-ClosedH11Bytes
$originalPin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($originalBytes))
$result=Confirm-H11ClosedRoleWindow $originalBytes $originalPin $authority $client $updateHeader $control $solveContexts
if ($result.Hold.WaitNs -ne 1002000000L -or $result.CatchupArrivals -ne 1 -or $result.FinalDebt -ne 0) { throw 'Original byte-backed recovery mismatch.' }
'PASS lossless byte-backed original window through first zero debt'
