param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='uncommitted-prefix';reason='Unproven pre-interruption committed prefix'; interrupted=$true; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log'
        (Get-Content -Raw -LiteralPath $p).Replace('"reply"','"trap"') | Set-Content -NoNewline -LiteralPath $p
    }}
'uncommitted-prefix'
