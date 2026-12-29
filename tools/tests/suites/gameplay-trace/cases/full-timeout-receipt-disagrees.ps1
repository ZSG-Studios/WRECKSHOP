param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-receipt-disagrees';reason='authoritative B:2 timeout';change={param($row,$fresh,$rows,$fixture) $fixture.PeerExpiryReceipt.tick=4}}
'full-timeout-receipt-disagrees'
