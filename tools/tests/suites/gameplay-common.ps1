#Requires -Version 7.2
. "$PSScriptRoot/../suite-runner.ps1"

# Shared by gameplay suite coordinators. Each case runs in its own script scope.
function Invoke-GameplayCases {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $SuiteRoot,
        [string] $CaseId,
        [int] $ExpectedCount = 0,
        [switch] $Report,
        [hashtable] $Inputs = @{}
    )
    $ErrorActionPreference = 'Stop'
    $manifest = Read-RegisteredSuite $SuiteRoot
    $suite = $manifest.Name
    if ($ExpectedCount -and $manifest.Cases.Count -ne $ExpectedCount) {
        throw "$suite requires $ExpectedCount cases in $SuiteRoot/suite.psd1"
    }
    $selector = if ($CaseId) { "$suite/$CaseId" } else { $suite }
    $plan = Resolve-SuiteSelection -Suites @($manifest) -Selectors @($selector)
    $completed = [Collections.Generic.List[object]]::new()
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process') -or
        $env:WRECKSHOP_FIXTURE_TASK -or $env:WRECKSHOP_FIXTURE_RUN) {
        . "$PSScriptRoot/../multiplayer/fixture-slot.ps1"
        $parent = if ($suite -ceq 'gameplay-variants') {
            Get-FixtureRunParent 'test-live-variants' 'variants'
        } elseif ($suite -cin 'gameplay-compare','gameplay-movement','gameplay-trace','gameplay-rejoin',
                            'gameplay-observations','gameplay-impairment','gameplay-d29','gameplay-full-plan') {
            $unit = switch ($suite) {
                'gameplay-d29' { 'd29-projection' }
                'gameplay-rejoin' { 'rejoin' }
                default { 'trace' }
            }
            Get-FixtureRunParent 'test-live-fixtures' $unit
        } else {
            throw "No registered fixture slot for $suite"
        }
        $runPath = Join-Path $parent "$suite-$([guid]::NewGuid().ToString('N'))"
    } else {
        $runPath = New-VerificationRun -Area testing
    }
    foreach ($entry in $plan.Cases) {
        $source = $entry.File
        try {
            if ([IO.Path]::GetRelativePath($SuiteRoot, $source).Replace('\','/') -cne "cases/$($entry.Id).ps1") {
                throw 'Case ID and relative source path differ.'
            }
            $parameters = $Inputs.Clone()
            $parameters.RunDirectory = $runPath
            $parameters.CaseDirectory = Join-Path $runPath $entry.Id
            [void][IO.Directory]::CreateDirectory($parameters.CaseDirectory)
            if (!$Report) {
                & $source -Inputs $parameters
                continue
            }
            $observed = @(& $source -Inputs $parameters)
            if ($observed.Count -ne 1 -or $null -eq $observed[0]) {
                throw "Expected one checked outcome, received $($observed.Count)"
            }
            $completed.Add([pscustomobject]@{
                Id=$entry.Id; File=[IO.Path]::GetFullPath($source); Result='pass'
                Value=$observed[0]; Directory=$parameters.CaseDirectory
            })
        } catch {
            throw "$suite/$($entry.Id) [$source] $($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
        }
    }
    if ($Report) {
        $result = [pscustomobject]@{
            Suite=$suite; Scope=if ($CaseId) { 'case' } else { 'suite' }
            Result='pass'; Cases=$completed.ToArray()
        }
        Assert-SuiteResult $plan $result
        $result
    }
}

# Legacy runners compare the original ordered inventory with real completions.
function Assert-GameplayOrder([string]$Suite, [string[]]$Expected, [object[]]$Observed) {
    if ($Observed.Count -ne $Expected.Count) { throw "$Suite expected $($Expected.Count) completions, received $($Observed.Count)" }
    for ($i=0; $i -lt $Expected.Count; $i++) {
        if ($Observed[$i] -isnot [string] -or $Observed[$i] -cne $Expected[$i]) {
            throw "$Suite case $($Expected[$i]) received '$($Observed[$i])' in position $i"
        }
    }
}
