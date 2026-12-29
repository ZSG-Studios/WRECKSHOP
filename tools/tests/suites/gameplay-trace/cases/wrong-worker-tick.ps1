param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='wrong-worker-tick';reason='tick correlation mismatch'; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log.incarnation-3'
        (Get-Content -Raw -LiteralPath $p).Replace('"requestTick":3','"requestTick":2') | Set-Content -NoNewline -LiteralPath $p
    }}
'wrong-worker-tick'
