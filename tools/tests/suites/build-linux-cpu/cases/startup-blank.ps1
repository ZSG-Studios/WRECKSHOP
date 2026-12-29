$program = "$roleDirectory/wreckshop"
if (!(Test-Path -LiteralPath $program -PathType Leaf)) { throw 'Build the server before the blank startup check.' }
if (Test-Path -LiteralPath "$root/experiences/sandbox") { throw 'The blank fixture requires Sandbox to be absent.' }
$start = New-HeadlessProcess $program @('--startup', $root, 'blank')
$start.RedirectStandardOutput = $true
$start.RedirectStandardError = $true
$process = [Diagnostics.Process]::Start($start)
try {
    $out = $process.StandardOutput.ReadToEndAsync()
    $errors = $process.StandardError.ReadToEndAsync()
    if (!$process.WaitForExit(60000)) {
        $process.Kill($true)
        $process.WaitForExit()
        throw 'Blank startup timed out.'
    }
    $actual = $out.GetAwaiter().GetResult()
    $stderr = $errors.GetAwaiter().GetResult()
    $expected = (Get-Content -LiteralPath "$root/experiences/blank/tests/expected/startup.txt") -join [char]10
    if ($process.ExitCode -ne 0 -or $stderr -or $actual -cne ($expected + [char]10)) {
        throw "Blank startup differed (exit $($process.ExitCode)). Stdout: $actual Stderr: $stderr"
    }
    Write-Output $actual.TrimEnd([char]10)
} finally {
    $process.Dispose()
}
