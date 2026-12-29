# No run directories exist. Only exclusive claims separate these two launches.
$worker = Join-Path $PSScriptRoot '../claim-worker.ps1'
$shell = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
$launches = @{}
try {
    foreach ($name in 'first', 'second') {
        $start = [Diagnostics.ProcessStartInfo]::new($shell)
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        foreach ($arg in '-NoProfile', '-NonInteractive', '-File', $worker, '-Data', $data, '-Name', $name) {
            $start.ArgumentList.Add($arg)
        }
        $launches[$name] = [Diagnostics.Process]::Start($start)
    }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while (!(Test-Path -LiteralPath "$data/first.ready") -or !(Test-Path -LiteralPath "$data/second.ready")) {
        if ($clock.ElapsedMilliseconds -ge 60000 -or $launches.first.HasExited -or $launches.second.HasExited) {
            throw 'Concurrent launches did not start.'
        }
        Start-Sleep -Milliseconds 20
    }
    Set-Content -LiteralPath "$data/go" -Value go
    $claimed = @(foreach ($name in $launches.Keys) {
        $process = $launches[$name]
        if (!$process.WaitForExit(60000) -or $process.ExitCode) { throw "Launch $name failed." }
        $names = @(Get-Content -LiteralPath "$data/$name.txt")
        if ($names.Count -ne 100) { throw "Launch $name returned $($names.Count) claims." }
        $names
    })
    if ($claimed.Count -ne 200 -or @($claimed | Sort-Object -Unique).Count -ne 200) {
        throw "Concurrent launches shared a run name: $($claimed.Count) claimed, $(@($claimed | Sort-Object -Unique).Count) unique"
    }
} finally {
    foreach ($process in $launches.Values) { $process.Dispose() }
}
