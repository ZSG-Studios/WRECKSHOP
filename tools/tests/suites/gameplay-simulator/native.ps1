# One binary per role and one self-test witness per run. Keep libtest stdout separate from CLI JSON.
function Get-SimulatorImage($State, [switch] $Units) {
    $name = if ($Units) { 'wreckshop-simulator-units.exe' } else { 'wreckshop-test-simulator.exe' }
    $path = Join-Path $State.Paths.testing $name
    $artifacts = $State.Receipt.build.artifacts
    if (!$artifacts.ContainsKey($name)) {
        $options = @('--edition=2021','--target',$pin.Target,'-C',"linker=$($State.Linker)",'-C','link-self-contained=yes')
        if ($Units) { $options += '--test' }
        $compilerLog = Join-Path $State.Paths.logs 'compile.log'
        Invoke-Compiler $State.Compiler @options $State.Source -o $path
        $artifacts[$name] = (Get-FileHash -LiteralPath $path).Hash
    }
    $path
}

# Older PowerShell redirection normalizes line endings. Keep the simulator's actual bytes for the reader.
function Invoke-SimulatorImage([string] $Program, [string[]] $Arguments, [string] $Stdout, [string] $Stderr) {
    $start = [Diagnostics.ProcessStartInfo]::new($Program)
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    $outFile = $errorFile = $process = $null
    try {
        $outFile = [IO.File]::Open($Stdout,'CreateNew','Write')
        $errorFile = [IO.File]::Open($Stderr,'CreateNew','Write')
        $process = [Diagnostics.Process]::Start($start)
        $outCopy = $process.StandardOutput.BaseStream.CopyToAsync($outFile)
        $errorCopy = $process.StandardError.BaseStream.CopyToAsync($errorFile)
        $process.WaitForExit()
        [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($outCopy,$errorCopy))
        $process.ExitCode
    } finally {
        if ($process) { $process.Dispose() }
        if ($outFile) { $outFile.Dispose() }
        if ($errorFile) { $errorFile.Dispose() }
    }
}

function Invoke-SimulatorCommand($State, [ValidateSet('identity','self-test','unsupported')][string] $Command) {
    $program = Get-SimulatorImage $State
    $stdout = Join-Path $State.Paths.logs "$Command.log"
    $stderr = Join-Path $State.Paths.logs "$Command-stderr.log"
    # The unsupported command has an intentional nonzero status, checked by its own case.
    $code = Invoke-SimulatorImage $program @($Command) $stdout $stderr
    $State.Receipt.commandExits[$Command] = $code
    @{ Exit=$code; Stdout=$stdout; Stderr=$stderr }
}

function Get-SimulatorOutput($State, [ValidateSet('identity','self-test')][string] $Command) {
    if (!$State.Output.ContainsKey($Command)) {
        $observed = Invoke-SimulatorCommand $State $Command
        if ($observed.Exit -ne 0 -or (Get-Item -LiteralPath $observed.Stderr).Length) {
            throw "Simulator $Command failed or emitted unexpected diagnostics."
        }
        $State.Output[$Command] = Get-Content -LiteralPath $observed.Stdout -Raw
    }
    $State.Output[$Command]
}

function Read-SimulatorUnitCases([string[]] $Lines, [string[]] $Expected) {
    $rows = @($Lines | Where-Object { $_ -cmatch '\S' })
    $count = $Expected.Count
    $filtered = 4 - $count
    $noun = if ($count -eq 1) { 'test' } else { 'tests' }
    $summary = '\Atest result: ok\. {0} passed; 0 failed; 0 ignored; 0 measured; {1} filtered out; finished in \d+(?:\.\d+)?s\z' -f $count,$filtered
    if ($count -notin 1,4 -or $rows.Count -ne $count + 2 -or
        $rows[0] -cne "running $count $noun" -or $rows[-1] -cnotmatch $summary) {
        throw "Simulator units require a single $count-pass libtest block with $filtered filtered out."
    }
    $names = foreach ($row in $rows[1..$count]) {
        $match = [regex]::Match($row, '\Atest (cases::[a-z0-9_]+) \.\.\. ok\z')
        if (!$match.Success) { throw "Invalid simulator unit result: $row" }
        $match.Groups[1].Value
    }
    $problems = @(Compare-Cases $Expected $names)
    if ($problems) { throw "Simulator unit inventory differs: $($problems -join ', ')" }
    $names
}

function Assert-SimulatorUnit($State, [string] $Selector) {
    if ($Selector -cnotin $State.NativeNames -or
        ("unit-" + $Selector.Substring(7).Replace('_','-')) -cne $State.CaseId -or
        !$State.Selected.Add($Selector)) {
        throw "Unknown or repeated native simulator selector $Selector."
    }
    if (!$State.Units) {
        $harness = Get-SimulatorImage $State -Units
        $options = @('--color','never','--test-threads=1')
        $expected = $State.NativeNames
        if ($State.Single) {
            $options += @('--exact',$Selector)
            $expected = @($Selector)
        }
        $unitLog = Join-Path $State.Paths.logs 'units.log'
        $unitErrors = Join-Path $State.Paths.logs 'units-stderr.log'
        $record = $State.Receipt.units
        $record.expected = $expected.Count
        $record.exitCode = Invoke-SimulatorImage $harness $options $unitLog $unitErrors
        if ($record.exitCode -ne 0 -or (Get-Item -LiteralPath $unitErrors).Length) {
            $State.Receipt.exitCode = $record.exitCode
            throw "Simulator units failed or emitted diagnostics (exit $($record.exitCode)). See $unitLog"
        }
        $record.logSha256 = (Get-FileHash -LiteralPath $unitLog).Hash
        $lines = @(Get-Content -LiteralPath $unitLog)
        $record.cases = @(Read-SimulatorUnitCases $lines $expected)
        $record.passed = $record.cases.Count
        $State.Units = @{ Path=$unitLog; Rows=$lines }
    }
    if ($Selector -cnotin $State.Receipt.units.cases) { throw "Missing exact simulator unit $Selector." }
}
