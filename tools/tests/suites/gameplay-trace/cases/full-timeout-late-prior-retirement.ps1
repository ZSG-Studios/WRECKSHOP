param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-late-prior-retirement';reason='native admission or prior retirement order';change={
        param($row,$fresh,$rows)
        $rows.Insert($rows.IndexOf($row),@{kind='retiredPeer';epoch=21;peer=402;player=302;tick=4
            reason='unknown';timeoutSeconds=10;idleMilliseconds=$null})
    }}
'full-timeout-late-prior-retirement'
