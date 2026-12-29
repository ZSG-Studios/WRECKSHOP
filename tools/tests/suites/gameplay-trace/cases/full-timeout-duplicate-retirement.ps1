param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-duplicate-retirement';reason='repeated or out-of-order native retirement';change={
        param($row,$fresh,$rows) $rows.Insert($rows.IndexOf($row)+1,$row.Clone())
    }}
'full-timeout-duplicate-retirement'
