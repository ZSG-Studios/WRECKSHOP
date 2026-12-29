#Requires -Version 7.2
# The registered launch-startup coordinator also supplies the legacy CORE-00 transcript.
param(
    # The program, then any arguments that come before the case's own.
    [Parameter(Mandatory)] [string[]] $Program,
    # What it links, one 'name version' per line, as `cargo tree --prefix none` prints it.
    [Parameter(Mandatory)] [string[]] $Dependencies,
    # A new folder for the package copies.
    [Parameter(Mandatory)] [string] $Work
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/suite-registry.ps1"
$suite = Read-RegisteredSuite "$PSScriptRoot/suites/launch-startup"
$plan = Resolve-SuiteSelection @($suite) @('launch-startup')
$suiteInputs = @{ Program = $Program; Dependencies = $Dependencies; Work = $Work }
$result = $null
& "$PSScriptRoot/suites/launch-startup/run.ps1" -Inputs $suiteInputs 6>&1 | ForEach-Object {
    if ($_ -is [Management.Automation.InformationRecord]) { $_.ToString() }
    elseif ($null -eq $result) { $result = $_ }
    else { throw 'Unexpected additional launch-startup verdict.' }
}
Assert-SuiteResult $plan $result
