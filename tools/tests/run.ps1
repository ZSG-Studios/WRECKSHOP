#Requires -Version 7.2
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory, ParameterSetName='List')][switch] $List,
    [Parameter(Mandatory, ParameterSetName='Suite')][string] $Suite,
    [Parameter(Mandatory, ParameterSetName='Case')][string] $Case,
    [Parameter(Mandatory, ParameterSetName='Batch')][string] $Batch,
    [switch] $Offline,
    [hashtable] $Inputs = @{},
    [string] $Linker,
    [string] $LinkerSha256,
    [string] $InputFile
)
$ErrorActionPreference = 'Stop'
if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process') -or
    $env:WRECKSHOP_FIXTURE_TASK -or $env:WRECKSHOP_FIXTURE_RUN) {
    throw 'Registered suite commands run only in the primary workspace. Keep the original validation slot entry points.'
}
. "$PSScriptRoot/suite-runner.ps1"
. "$PSScriptRoot/suite-dispatch.ps1"

$inventory = @(Get-RegisteredSuites)
if (!$inventory.Count) { throw 'No registered test suites.' }
$route = $PSCmdlet.ParameterSetName
if ($route -ceq 'List') {
    if (!$List -or $PSBoundParameters.ContainsKey('Linker') -or $PSBoundParameters.ContainsKey('LinkerSha256') -or
        $PSBoundParameters.ContainsKey('Inputs') -or $PSBoundParameters.ContainsKey('InputFile')) {
        throw 'List requires no test inputs.'
    }
    foreach ($registered in $inventory) {
        "$($registered.Name) ($($registered.Cases.Count))"
        foreach ($entry in $registered.Cases) {
            $relative = [IO.Path]::GetRelativePath($registered.Root, $entry.File).Replace('\','/')
            "  $($registered.Name)/$($entry.Id)  $relative"
        }
    }
    return
}

if (!$Offline) { throw 'Registered test execution requires -Offline.' }
$selectors = switch ($route) {
    'Suite' {
        if ($Suite.Contains('/')) { throw 'Suite requires a suite name.' }
        $Suite
    }
    'Case' {
        if (!$Case.Contains('/')) { throw 'Case requires suite/case.' }
        $Case
    }
    'Batch' { $Batch.Split(',') }
    default { throw 'Unknown selection mode.' }
}
$plans = @(Resolve-SuiteSelection -Suites $inventory -Selectors @($selectors))
if ($PSBoundParameters.ContainsKey('Linker') -or $PSBoundParameters.ContainsKey('LinkerSha256')) {
    if (!$IsLinux -or !$Linker -or !$LinkerSha256 -or $PSBoundParameters.ContainsKey('Inputs') -or
        $PSBoundParameters.ContainsKey('InputFile') -or @($plans | Where-Object Name -cne 'build-linux-cpu').Count) {
        throw 'The Linux task requires build-linux-cpu selectors and the original linker pair.'
    }
    $Inputs = @{ 'build-linux-cpu' = @{ Linker = $Linker; LinkerSha256 = $LinkerSha256 } }
}
$inputDigest = $null
if ($PSBoundParameters.ContainsKey('InputFile')) {
    if ($PSBoundParameters.ContainsKey('Inputs') -or [IO.Path]::GetExtension($InputFile) -cne '.psd1') {
        throw 'Supply either Inputs or a single .psd1 InputFile.'
    }
    $inputDigest = (Get-FileHash -LiteralPath $InputFile -Algorithm SHA256 -ErrorAction Stop).Hash
    $Inputs = Import-PowerShellDataFile -LiteralPath $InputFile -ErrorAction Stop
    if ((Get-FileHash -LiteralPath $InputFile -Algorithm SHA256 -ErrorAction Stop).Hash -cne $inputDigest) {
        throw 'InputFile changed during import.'
    }
}
Invoke-VerificationBatch -Plans $plans -Route $route -Inputs $Inputs -InputDigest $inputDigest
