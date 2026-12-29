param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='unproven-prefix-gap';reason='Worker completion producer identity mismatch'; interrupted=$true; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log'
        (Get-Content -Raw -LiteralPath $p).Replace('"sequence":1','"sequence":2') | Set-Content -NoNewline -LiteralPath $p
    }}
'unproven-prefix-gap'
