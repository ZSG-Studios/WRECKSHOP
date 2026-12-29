# A parent that never releases the gate must not strand the worker.
try {
    & (Join-Path $PSScriptRoot '../claim-worker.ps1') -Data $data -Name timeout -GateTimeoutMs 0
    throw 'Missing gate unexpectedly admitted a launch.'
} catch {
    if ($_.Exception.Message -cne 'Run history start signal timed out.') { throw }
}
if (!(Test-Path -LiteralPath "$data/timeout.ready") -or (Test-Path -LiteralPath "$data/tmp/run-claims")) {
    throw 'The worker must reach the gate and stop before claiming names.'
}
