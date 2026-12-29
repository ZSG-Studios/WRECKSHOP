param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-missing-receipt';reason='Missing observed old-peer expiry';change={
        param($row,$fresh,$rows,$fixture) $fixture.PeerExpiryReceipt=$null
    }}
'full-timeout-missing-receipt'
