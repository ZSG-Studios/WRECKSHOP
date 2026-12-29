#Requires -Version 7.2
param(
    [Parameter(Mandatory)][string] $Data,
    [Parameter(Mandatory)][ValidateSet('first','second','timeout')][string] $Name,
    [int] $GateTimeoutMs = 60000
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../../../runs.ps1')
Set-Content -LiteralPath "$data/$Name.ready" -Value ready
$gateClock = [Diagnostics.Stopwatch]::StartNew()
while (!(Test-Path -LiteralPath "$data/go")) {
    if ($gateClock.ElapsedMilliseconds -ge $GateTimeoutMs) { throw 'Run history start signal timed out.' }
    Start-Sleep -Milliseconds 1
}
$time = [DateTime]::new(2025, 12, 27, 14, 0, 0, [DateTimeKind]::Utc)
$names = foreach ($index in 1..100) { New-RunId $time @('workspace/test') }
Set-Content -LiteralPath "$data/$Name.txt" -Value $names
