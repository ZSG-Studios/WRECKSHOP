param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-at-exclusive-cutoff';reason='Missing observed old-peer expiry';change={
        param($row,$fresh,$rows,$fixture) $row.tick=6; $fixture.PeerExpiryReceipt.tick=6
    }}
'full-timeout-at-exclusive-cutoff'
