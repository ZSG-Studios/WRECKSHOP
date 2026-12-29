$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$originalBytes=New-ClosedH11Bytes
$originalPin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($originalBytes))
$later.h11Hold=$hold.Clone()
$borrowedBytes=New-ClosedH11Bytes
$borrowedPin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($borrowedBytes))
Refuse 'substitute byte stream against original pin' 'source digest mismatch' {Confirm-H11ClosedRoleWindow $borrowedBytes $originalPin $authority $client $updateHeader $control $solveContexts}
