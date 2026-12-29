param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='missing-fresh-commit';reason='fresh post-restart commit'; interrupted=$true; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log.incarnation-3'
        (Get-Content -Raw -LiteralPath $p).Replace('"reply"','"trap"') | Set-Content -NoNewline -LiteralPath $p
    }}
'missing-fresh-commit'
