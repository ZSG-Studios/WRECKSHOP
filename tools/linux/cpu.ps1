#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('role-graph', 'build-server', 'build-worker', 'test-server', 'test-worker', 'test-world',
        'check-rust-worker', 'startup-blank')]
    [string] $Command,
    [Parameter(Mandatory)] [string] $Linker,
    [Parameter(Mandatory)] [ValidatePattern('\A[0-9A-Fa-f]{64}\z')] [string] $LinkerSha256
)

$ErrorActionPreference = 'Stop'
if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'Linux x64 is required.'
}
# Build and package-wide Cargo commands remain native dispatchers. Only the
# three CPU checks below own PowerShell verdicts.
$Command = $Command.ToLowerInvariant()
if ($Command -in 'role-graph','check-rust-worker','startup-blank') {
    & "$PSScriptRoot/../tests/suites/build-linux-cpu/run.ps1" -CaseId $Command -Legacy `
        -Inputs @{ Linker = $Linker; LinkerSha256 = $LinkerSha256 }
    return
}
. "$PSScriptRoot/cpu-context.ps1"
$verb = if ($Command.StartsWith('build-')) { 'build' } else { 'test' }
$package = switch ($Command) {
    { $_ -in 'build-server', 'test-server' } { 'wreckshop' }
    { $_ -in 'build-worker', 'test-worker' } { 'wreckshop-worker' }
    'test-world' { 'wreckshop-world' }
}
$arguments = @($verb, '--locked', '--offline', '--target', $target, '--target-dir', $targetDir, '-p', $package)
if ($package -eq 'wreckshop') { $arguments += $roleFlags }
Invoke-LinuxCpuProcess (New-HeadlessProcess $cargo $arguments) "Offline Cargo $verb for $package"
