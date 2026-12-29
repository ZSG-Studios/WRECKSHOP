#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{}, [switch] $Legacy)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../build-selection.ps1"
$selector = 'build-linux-cpu'
if ($PSBoundParameters.ContainsKey('CaseId')) { $selector += "/$CaseId" }
$suite = Read-BuildSuite $PSScriptRoot @('role-graph','check-rust-worker','startup-blank')
$selection = Resolve-SuiteSelection @($suite) @($selector)
$progress = Get-BuildProgress $suite.Root $CaseId
if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'Linux x64 is required.'
}
if ($Inputs.psbase.Count -ne 2 -or $Inputs.Linker -isnot [string] -or $Inputs.LinkerSha256 -isnot [string] -or
    $Inputs.LinkerSha256 -cnotmatch '\A[0-9A-Fa-f]{64}\z') {
    throw 'build-linux-cpu requires Linker and LinkerSha256.'
}
$Linker = $Inputs.Linker
$LinkerSha256 = $Inputs.LinkerSha256
$Command = 'headless'
. "$PSScriptRoot/../../../linux/cpu-context.ps1"
$output = Join-Path $data "tmp/cpu-$([guid]::NewGuid().ToString('N'))"
if ($progress) { $progress.Scratch = 'linux/tmp/' + [IO.Path]::GetFileName($output) }
$rows = @()
foreach ($entry in $selection.Cases) {
    try {
        $temporary = Join-Path $output $entry.Id
        [void][IO.Directory]::CreateDirectory($temporary)
        if ($Legacy) { & $entry.File }
        else { & $entry.File | Out-Host }
        if ($progress) { $progress.Observed.Add($entry.Id) }
        $rows += [pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' }
    } catch { throw "$($suite.Name)/$($entry.Id) [$($entry.File)] $($_.Exception.Message)" }
}
if (!$Legacy) {
    [pscustomobject]@{
        Suite = $suite.Name
        Scope = if ($CaseId) { 'case' } else { 'suite' }
        Result = 'pass'
        Cases = $rows
    }
}
