#Requires -Version 7.2
# Each SDK fixture is an indivisible ordered worker exchange, including recovery.
# Select the guest at the existing launcher so a focused case never builds its peers.
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$selector = 'native-guests'
if ($CaseId) { $selector += "/$CaseId" }
$registered = Read-RegisteredSuite $PSScriptRoot
$plan = Resolve-SuiteSelection @($registered) @($selector)
$tools = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
$repo = Split-Path -Parent $tools

function Select-NativeGuest([string] $Language, [string] $Profile) {
    $packages = @($inventory.Packages | Where-Object { $_.State -ceq 'current' -and $_.Language -ceq $Language })
    if ($entry.Id -cne "$Language-shared-abi-v2" -or $packages.Count -ne 1) {
        throw "Expected one current guest for $Language."
    }
    $package = $packages[0]
    $problems = @(Test-Package $repo $package $inventory)
    if ($problems.Count) { throw ($problems -join ', ') }
    [pscustomobject]@{
        Id = $entry.Id; File = $entry.File; Language = $Language; Profile = $Profile
        Package = $package; NativeSource = "$($package.Path)/tests/validation.toml"
    }
}

function Invoke-GuestBatch($GuestRecords, [hashtable] $Options) {
    $matrix = $null
    $chosen = $GuestRecords.Language -join ','
    . "$tools/wreckshop.ps1" -Command check -Language $chosen -Offline @Options | Out-Host
    if (!$matrix -or $matrix.result -cne 'pass' -or $matrix.exitCode -ne 0 -or
        $matrix.counts.expected -ne $GuestRecords.Count -or $matrix.counts.executed -ne $GuestRecords.Count -or
        $matrix.counts.passed -ne $GuestRecords.Count -or $matrix.children.Count -ne $GuestRecords.Count) {
        throw "The native guest run did not pass exactly $($GuestRecords.Count) selected guests."
    }
    . "$tools/tests/abi.ps1"
    $workerHash = Get-ArtifactHash "$data/build/debug/wreckshop-worker.exe"
    if ($workerHash -cnotmatch '\A[A-F0-9]{64}\z') { throw 'Missing guest worker executable.' }
    foreach ($item in $GuestRecords) {
        try {
            $child = @($matrix.children | Where-Object addon -ceq $item.Package.Id)
            $target = @($targets | Where-Object Id -ceq $item.Language)
            if ($child.Count -ne 1 -or $target.Count -ne 1 -or $target[0].Profile -cne $item.Profile) {
                throw 'Guest, toolchain or profile differs.'
            }
            $guestRun = Get-RunPaths $item.Package.Path
            $path = "$($guestRun.validation)/result.json"
            $bytes = [IO.File]::ReadAllBytes($path)
            $childResult = [Text.UTF8Encoding]::new($false,$true).GetString($bytes) | ConvertFrom-Json -NoEnumerate
            $relative = Get-RunRelativePath $matrixPaths.validation $path
            Assert-AbiChild $matrix $item.Package $target[0] $child[0] $childResult $guestRun $relative $workerHash
            $lines = @(Read-GuestWorkerLog $item.Package.Id "$($guestRun.logs)/test.log" $childResult.testLogSha256)
            $errors = @(Compare-GuestCases $item.Package.Id @(Get-WireCases $inventory) $lines)
            if ($errors.Count) { throw ($errors -join ', ') }
            [pscustomobject]@{
                Id = $item.Id; File = $item.File; Result = 'pass'; NativeSource = $item.NativeSource
                Guest = $item.Package.Id; Run = $matrix.run; ReceiptSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
            }
        } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
        catch { throw "native-guests/$($item.Id) [$($item.NativeSource)] $($_.Exception.Message)" }
    }
}

$previous = [Environment]::GetEnvironmentVariable('PSModulePath','Process')
$source = 'suite.psd1'
try {
    if ($null -eq $Inputs -or @($Inputs.psbase.Keys | Where-Object { $_ -cnotin 'Offline','RunLabel','KeepRuns','Rebuild' }).Count -or
        ($Inputs.ContainsKey('Offline') -and ($Inputs.Offline -isnot [bool] -or !$Inputs.Offline))) {
        throw 'Only offline checks with optional RunLabel, KeepRuns and Rebuild are supported.'
    }
    $options = $Inputs.Clone()
    $options.Remove('Offline')
    . "$tools/discovery.ps1"
    $inventory = Get-Inventory
    if ($inventory.Languages.Count -ne 9 -or
        ($registered.Cases.Id -join ',') -cne (($inventory.Languages | ForEach-Object { "$_-shared-abi-v2" }) -join ',')) {
        throw 'SDK guest coverage differs from the nine declared languages.'
    }
    $selected = @(foreach ($entry in $plan.Cases) {
        $source = $entry.File
        if ($source -cne (Join-Path $PSScriptRoot "cases/$($entry.Id).ps1")) { throw 'Displaced guest adapter.' }
        $guest = & $source
        if (!$?) { throw 'Guest adapter failed.' }
        if ($guest -isnot [pscustomobject] -or $guest.Id -cne $entry.Id) { throw 'Missing guest selector.' }
        $guest
    })
    $source = $selected.NativeSource -join ', '
    $rows = @(Invoke-GuestBatch $selected $options)
    $result = [pscustomobject]@{
        Suite = $plan.Name; Scope = if ($CaseId) { 'case' } else { 'suite' }
        Result = 'pass'; Cases = $rows
    }
    . "$PSScriptRoot/../native-evidence.ps1"
    Save-NativeSuiteEvidence $plan $result
    $result
} catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
catch { throw "$selector [$source] $($_.Exception.Message)" }
finally { [Environment]::SetEnvironmentVariable('PSModulePath', ($previous ?? [NullString]::Value), 'Process') }
