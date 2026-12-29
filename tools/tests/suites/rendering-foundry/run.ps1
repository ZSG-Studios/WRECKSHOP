#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
. "$PSScriptRoot/../../../runs.ps1"
. "$PSScriptRoot/native.ps1"

$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Cases.Count -ne 12) { throw 'rendering-foundry/suite.psd1 requires all 12 cases.' }
$selector = if ($CaseId) { "rendering-foundry/$CaseId" } else { 'rendering-foundry' }
$plan = Resolve-SuiteSelection @($suite) @($selector)
$foundry = [IO.Path]::GetFullPath("$PSScriptRoot/../../../foundry")
$data = [IO.Path]::GetFullPath("$PSScriptRoot/../../../../.data")
$cases = @(foreach ($entry in $plan.Cases) {
    try {
        $case = & $entry.File
        if ($case -isnot [hashtable] -or $case.Id -isnot [string] -or $case.Id -cne $entry.Id -or
            $case.Phase -isnot [string] -or
            $case.Phase -cnotin 'Installed','Operator','Conformance' -or
            ($case.Phase -cne 'Installed' -and $case.Fixture -cnotin 'wheel-chock','lever-rig') -or
            $case.Source -isnot [string] -or !(Test-Path -LiteralPath "$foundry/$($case.Source)" -PathType Leaf)) {
            throw 'Expected one native adapter with a matching existing source.'
        }
        $case
    } catch {
        throw "rendering-foundry/$($entry.Id) [$($entry.File)] $($_.Exception.Message)"
    }
})

$installed = @($cases | Where-Object { $_.Phase -ceq 'Installed' })
$source = @($cases | Where-Object { $_.Phase -cne 'Installed' })
$checks = @($cases | Where-Object { $_.Phase -ceq 'Conformance' })
$context = ($cases | ForEach-Object { "rendering-foundry/$($_.Id) [$($_.Source)]" }) -join ', '
try {
    if ($Inputs.psbase.Count -ne 1 -or $Inputs.psbase.Keys -cnotcontains 'Blender' -or
        $Inputs.Blender -isnot [string] -or [string]::IsNullOrWhiteSpace($Inputs.Blender) -or
        !(Test-Path -LiteralPath $Inputs.Blender -PathType Leaf)) {
        throw 'Opt in with Blender set to an existing Blender 5.3 executable path.'
    }
    $blender = (Get-Item -LiteralPath $Inputs.Blender).FullName
    if ($checks.Count) {
        $python = Join-Path (Split-Path -Parent $blender) '5.3/python/bin/python.exe'
        if (!(Test-Path -LiteralPath $python -PathType Leaf)) { throw "Missing bundled Python at $python" }
    }
    $run = New-RunId ([datetime]::UtcNow) @('foundry/0','foundry/2') 'operator'
    $flags = @('--background','--factory-startup','--offline-mode')
    if ($installed.Count) {
        $output = "$data/testing/foundry/0/$run"
        Invoke-FoundryProfile $output {
            $package = "$output/wreckshop_foundry-0.1.0.zip"
            Invoke-FoundryProcess 'extension build' $blender ($flags + @(
                '--command','extension','build','--source-dir',"$foundry/blender",'--output-dir',$output))
            if (!(Test-Path -LiteralPath $package -PathType Leaf)) { throw "Missing extension ZIP at $package" }
            Invoke-FoundryProcess 'extension install' $blender ($flags + @(
                '--command','extension','install-file','--repo','user_default','--no-prefs',$package))
            $script = "$foundry/blender/tests/headless.py"
            $arguments = $flags + @('--python-exit-code','1','--python',$script,'--',$output)
            Invoke-FoundryProcess $script $blender ($arguments + (Get-FoundrySelectors $installed)) $installed
        }
    }
    if ($source.Count) {
        $output = "$data/testing/foundry/2/$run"
        Invoke-FoundryProfile $output {
            $script = "$foundry/validation/make_fixtures.py"
            $arguments = $flags + @('--python-exit-code','1','--python',$script,'--',$output)
            $operators = @($source | Where-Object { $_.Phase -ceq 'Operator' })
            $fixtures = @($source | ForEach-Object { $_.Fixture } | Sort-Object -Unique)
            Invoke-FoundryProcess $script $blender ($arguments + (Get-FoundrySelectors $source)) $operators $fixtures
            foreach ($fixture in $fixtures) {
                foreach ($suffix in '.blend','.glb') {
                    $file = Get-Item -LiteralPath "$output/$fixture$suffix"
                    if ($file.PSIsContainer -or !$file.Length) { throw "Empty fixture at $file" }
                }
            }
            if ($checks.Count) {
                $script = "$foundry/validation/check_glb.py"
                Invoke-FoundryProcess $script $python (@($script,$output) + (Get-FoundrySelectors $checks)) $checks
            }
        }
    }
} catch {
    throw "$context failed. $($_.Exception.Message)"
}

[pscustomobject]@{
    Suite = $suite.Name
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = @(foreach ($entry in $plan.Cases) {
        [pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' }
    })
}
