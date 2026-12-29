$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$hold.resumedNs=8004010000L
$lateBytes=New-ClosedH11Bytes
$latePin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($lateBytes))
Refuse 'resume after original fixed processing' 'hold resumes after fixed processing starts' {Confirm-H11ClosedRoleWindow $lateBytes $latePin $authority $client $updateHeader $control $solveContexts}
