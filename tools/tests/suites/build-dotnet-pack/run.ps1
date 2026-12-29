#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
$selector = 'build-dotnet-pack'
if ($PSBoundParameters.ContainsKey('CaseId')) { $selector += "/$CaseId" }
if ($null -eq $Inputs -or ($Inputs.psbase.Count -and ($Inputs.psbase.Count -ne 1 -or
    'Offline' -cnotin $Inputs.psbase.Keys -or $Inputs.Offline -isnot [bool] -or !$Inputs.Offline))) {
    throw 'build-dotnet-pack always runs offline and takes no other inputs.'
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
    [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64' -or
    $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')) {
    throw 'build-dotnet-pack requires the primary Windows x64 workspace.'
}
$toolsDirectory = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
$modules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
try {
    . "$toolsDirectory/workspace.ps1"
    . "$toolsDirectory/discovery.ps1"
    . "$toolsDirectory/tests/suite-runner.ps1"
    . "$PSScriptRoot/inventory.ps1"
    . "$PSScriptRoot/harness.ps1"

    $suite = Read-RegisteredSuite $PSScriptRoot
    $plan = Resolve-SuiteSelection -Suites @($suite) -Selectors @($selector)
    Assert-ValidationMain
    if ($pin.Target -cne 'x86_64-pc-windows-gnullvm') { throw "Unknown packer target $($pin.Target)." }
    $sources = @('Cargo.lock','Cargo.toml','.cargo/config.toml','tools/addons/dotnet/pack',
        'tools/tests/expected.psd1','tools/tests/suites/build-dotnet-pack','tools/windows/rust.psd1',
        'tools/cargo.ps1','tools/workspace.ps1','tools/windows/toolchain.ps1','tools/discovery.ps1')
    $before = Get-InputHashes $root $sources
    $tests = @(Get-DotnetPackSelection $suite $plan (Get-Inventory))
    $run = New-VerificationRun -Area testing -DataRoot $data
    $progress = Get-Variable -Name verificationProgress -ValueOnly -ErrorAction Ignore
    if ($progress -isnot [hashtable] -or $progress.Root -cne $plan.Root -or $progress.CaseId -cne $plan.CaseId) {
        $progress = $null
    } else { $progress.Scratch = [IO.Path]::GetFileName($run) }
    Write-Host "$selector evidence in $run"
    $before | ConvertTo-Json | Set-Content -LiteralPath "$run/inputs.json"
    $tests | Select-Object Id, Name, Source | ConvertTo-Json -AsArray | Set-Content -LiteralPath "$run/selection.json"
    $evidence = Invoke-DotnetPackTests $tests $run
    $state = Get-ResultState $root $before $sources
    if ($state -cne 'current') { throw "Packer inputs changed during the run. $state" }
    $evidence | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$run/native.json"
    $rows = @(foreach ($test in $tests) {
        Write-Host "PASS $($test.Name) [$($test.Source)]"
        if ($progress) { $progress.Observed.Add($test.Id) }
        [pscustomobject]@{ Id = $test.Id; File = $test.File; Result = 'pass' }
    })
    $result = [pscustomobject]@{
        Suite = $suite.Name
        Scope = if ($plan.CaseId) { 'case' } else { 'suite' }
        Result = 'pass'
        Cases = $rows
    }
    Assert-SuiteResult $plan $result
    $result
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($modules ?? [NullString]::Value), 'Process')
}
