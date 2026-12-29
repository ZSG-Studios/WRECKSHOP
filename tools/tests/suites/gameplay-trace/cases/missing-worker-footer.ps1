param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='missing-worker-footer';reason='Missing complete worker footer'; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log.incarnation-3'
        $first = Get-Content -LiteralPath $p -TotalCount 1
        $first | Set-Content -LiteralPath $p
    }}
'missing-worker-footer'
