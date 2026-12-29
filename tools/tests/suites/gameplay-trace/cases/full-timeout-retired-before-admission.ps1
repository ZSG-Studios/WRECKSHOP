param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-retired-before-admission';reason='repeated or out-of-order native retirement';change={
        param($row,$fresh,$rows) $rows.Remove($row); $rows.Insert(0,$row)
    }}
'full-timeout-retired-before-admission'
