param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='missing-complete-host-stop';reason='Missing complete authority footer'; change={
        param($f) $p=Join-Path $f.LogDirectory 'host.trace.jsonl.authority.jsonl'
        (Get-Content -Raw -LiteralPath $p).Replace('"stopComplete":true','"stopComplete":false') | Set-Content -NoNewline -LiteralPath $p
    }}
'missing-complete-host-stop'
