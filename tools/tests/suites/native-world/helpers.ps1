function Invoke-WorldCargo([string[]] $CargoArgs, [string] $Exact) {
    $CargoArgs += '--locked'
    if ($Offline) { $CargoArgs += '--offline' }
    if ($Exact) { $CargoArgs += '--', '--exact', $Exact }
    & "$PSScriptRoot/../../../cargo.ps1" @CargoArgs
    if ($LASTEXITCODE) { throw "cargo $($CargoArgs -join ' ') failed with code $LASTEXITCODE" }
}

# Runtime packages only. Build tools and procedural macros never reach the process.
function Get-RuntimePackages([string] $Package) {
    Invoke-WorldCargo @('tree', '-p', $Package, '-e', 'normal,no-proc-macro', '--prefix', 'none', '--format', '{p}') |
        ForEach-Object {
            if ($_ -cnotmatch '^(\S+) v(\S+)(?: \((?!\*)(.+?)\))?(?: \(\*\))?$') { throw "Unreadable cargo tree line: $_" }
            [pscustomobject]@{ Name = $Matches[1]; Version = $Matches[2]; Path = $Matches[3] }
        } | Sort-Object Name, Version -Unique
}

function Get-ForbiddenPackages([object[]] $Packages) {
    $Packages.Name | Where-Object { $_ -cmatch $worldForbidden } | Sort-Object -Unique
}

function Test-WorldGraph([object[]] $Packages) {
    $metadata = Invoke-WorldCargo @('metadata', '--no-deps', '--format-version', '1') | ConvertFrom-Json
    $declared = @(($metadata.packages | Where-Object name -ceq 'wreckshop-world').dependencies)
    if ((($declared.name | Sort-Object) -join ',') -cne ($worldDependencies -join ',')) {
        "direct dependencies are $($declared.name -join ', ')"
    }
    foreach ($dependency in $declared | Where-Object uses_default_features) {
        "$($dependency.name) enables default features"
    }
    foreach ($name in Get-ForbiddenPackages $Packages) { "forbidden package $name" }
    foreach ($package in $Packages | Where-Object Path) {
        $path = [IO.Path]::GetRelativePath($root, $package.Path).Replace('\', '/')
        if ($path -cne 'game/shared/world' -and !$path.StartsWith('engine/bevy/crates/')) {
            "path dependency $($package.Name) at $path"
        }
    }
    Get-ChildItem -LiteralPath "$root/game/shared/world" -Recurse -File |
        Select-String -CaseSensitive -Pattern '\b(?:sdk|addons|experiences)[\\/]' |
        ForEach-Object { "$($_.Filename):$($_.LineNumber) names a creator path" }
}

# Runs one probe. It prints its report and `ready`, then waits for its input to close.
function Invoke-Probe([string] $File, [string[]] $Arguments, [int] $Seconds = 30) {
    $start = [Diagnostics.ProcessStartInfo]::new($File)
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $probe = @{ Lines = @(); Problem = $null; Modules = @(); Children = @(); Window = $null }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $errors = $process.StandardError.ReadToEndAsync()
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while ($true) {
            $read = $process.StandardOutput.ReadLineAsync()
            $left = [math]::Max(0, $Seconds * 1000 - $clock.ElapsedMilliseconds)
            if (!$read.Wait([int]$left)) { $probe.Problem = 'timeout'; return $probe }
            if ($null -eq $read.Result) {
                $probe.Problem = "ended before ready: $($errors.Result.Trim())"
                return $probe
            }
            if ($read.Result -ceq 'ready') { break }
            $probe.Lines += $read.Result
        }

        $process.Refresh()
        $probe.Window = [long]$process.MainWindowHandle
        $probe.Modules = @($process.Modules.FileName)
        # Windows reuses process IDs, so an older process is not a child. Its own console
        # host is one, because CreateNoWindow gives the probe a hidden console.
        $probe.Children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $($process.Id)" -ErrorAction Stop |
            Where-Object { $_.CreationDate -ge $process.StartTime -and
                $_.ExecutablePath -ne "$env:SystemRoot\System32\conhost.exe" } | ForEach-Object Name)

        $process.StandardInput.Close()
        $rest = $process.StandardOutput.ReadToEndAsync()
        if (!$process.WaitForExit(5000)) { $probe.Problem = 'did not stop within 5 seconds'; return $probe }
        $probe.Lines += @($rest.Result -split '\r?\n' | Where-Object { $_ })
        if ($process.ExitCode) { $probe.Problem = "exit code $($process.ExitCode): $($errors.Result.Trim())" }
        return $probe
    } finally {
        if (!$process.HasExited) {
            $process.Kill($true)
            if (!$process.WaitForExit(5000)) { $probe.Problem = 'could not be stopped' }
        }
        $process.Dispose()
    }
}

# The report ends where the probe's facts about this one run begin.
function Get-ProbeReport([string[]] $Lines) {
    foreach ($line in $Lines) {
        if ($line.StartsWith('completed ')) { return }
        $line
    }
}

function Get-FirstDifference([string[]] $Expected, [string[]] $Actual) {
    for ($index = 0; $index -lt [math]::Max($Expected.Count, $Actual.Count); $index++) {
        if ($Expected[$index] -cne $Actual[$index]) {
            return "line $($index + 1): expected '$($Expected[$index])', actual '$($Actual[$index])'"
        }
    }
}

function Test-ProbeRun([hashtable] $Probe, [string[]] $Expected, [int] $Workers, [string] $Completed) {
    if ($Probe.Problem) { return $Probe.Problem }
    $report = @(Get-ProbeReport $Probe.Lines)
    Get-FirstDifference $Expected $report
    Get-FirstDifference @(
        "completed $Completed"
        "workers compute $Workers jobs $Workers"
        "stopped $Workers of $Workers"
    ) @($Probe.Lines | Select-Object -Skip $report.Count)
}

function Test-ProbeProcess([string] $File, [hashtable] $Probe) {
    if ($Probe.Problem) { return $Probe.Problem }
    if (!$Probe.Modules) { 'no modules were read' }
    foreach ($module in $Probe.Modules) {
        if ((Split-Path -Leaf $module) -match $worldForbiddenModules -or
            ($module -ne $File -and !$module.StartsWith("$env:SystemRoot\", 'OrdinalIgnoreCase'))) {
            "unexpected module $module"
        }
    }
    if ($Probe.Window) { 'opened a window' }
    if ($Probe.Children) { "started $($Probe.Children -join ', ')" }
}
