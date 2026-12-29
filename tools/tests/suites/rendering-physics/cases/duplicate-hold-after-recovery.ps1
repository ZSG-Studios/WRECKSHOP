$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$later.h11Hold=$hold.Clone()
$borrowedBytes=New-ClosedH11Bytes
$borrowedPin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($borrowedBytes))
Refuse 'duplicate native hold after first zero debt' 'exactly one EN67 hold' {Confirm-H11ClosedRoleWindow $borrowedBytes $borrowedPin $authority $client $updateHeader $control $solveContexts}
