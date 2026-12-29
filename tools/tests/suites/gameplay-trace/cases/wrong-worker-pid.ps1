param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='wrong-worker-pid';reason='worker identity mismatch'; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log.incarnation-3'
        (Get-Content -Raw -LiteralPath $p).Replace('"pid":213','"pid":333') | Set-Content -NoNewline -LiteralPath $p
    }}
'wrong-worker-pid'
