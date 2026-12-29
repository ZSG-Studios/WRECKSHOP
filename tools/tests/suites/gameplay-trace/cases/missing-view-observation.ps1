param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='missing-view-observation';reason='Missing client movement view'; change={
        param($f) $p=Join-Path $f.LogDirectory 'b3.log'
        $line = Get-Content -LiteralPath $p -TotalCount 1
        $line | Set-Content -LiteralPath $p
    }}
'missing-view-observation'
