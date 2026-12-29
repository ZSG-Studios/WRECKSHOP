param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-replacement-before-retirement';reason='authoritative B:2 timeout';change={
        param($row,$fresh,$rows) $rows.Remove($fresh); $rows.Insert($rows.IndexOf($row),$fresh)
    }}
'full-timeout-replacement-before-retirement'
