#Requires -Version 7.2
function Assert-VerificationInputs([object[]] $Plans, $Inputs) {
    if ($Inputs -isnot [hashtable]) { throw 'Inputs must map selected suite names to hashtables.' }
    foreach ($key in $Inputs.psbase.Keys) {
        if ($key -isnot [string] -or $key -cnotin $Plans.Name -or $Inputs[$key] -isnot [hashtable]) {
            throw 'Every input must name an exact selected suite and supply a hashtable.'
        }
    }
}

function Get-VerificationArguments($Plan, [hashtable] $Arguments) {
    $copy = Copy-VerificationValue $Arguments
    if ($copy.ContainsKey('Offline') -and ($copy.Offline -isnot [bool] -or !$copy.Offline)) {
        throw 'Offline must be true for registered test commands.'
    }
    if ($Plan.Name -cin 'launch-trial-rust','native-world' -or
        ($Plan.Name -ceq 'native-abi' -and !$Plan.CaseId)) {
        $copy.Offline = $true
    }
    $copy
}

function Get-VerificationSources($Plan) {
    # Pin the selected scripts, local shared fixtures, common coordinators and reviewed routing.
    # Domain runners still own native binary, receipt, dependency and external evidence checks.
    $files = @($Plan.Cases.File) + @($Plan.Coordinator, (Join-Path $Plan.Root 'suite.psd1'))
    $files += @("$PSScriptRoot/run.ps1", "$PSScriptRoot/suite-registry.ps1", "$PSScriptRoot/suite-runner.ps1",
        "$PSScriptRoot/suite-dispatch.ps1", "$PSScriptRoot/expected.psd1", "$PSScriptRoot/../../xmake.lua")
    $files += @("$PSScriptRoot/../discovery.ps1", "$PSScriptRoot/../workspace.ps1", "$PSScriptRoot/../runs.ps1")
    foreach ($folder in $Plan.Root, (Split-Path -Parent $Plan.Root)) {
        foreach ($item in Get-ChildItem -LiteralPath $folder -File -Force -ErrorAction Stop) {
            if ($item.Extension -notin '.ps1','.psm1','.psd1','.py','.rs') { continue }
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked suite input $($item.FullName)." }
            $files += $item.FullName
        }
    }
    foreach ($file in $files | Sort-Object -Unique -CaseSensitive) {
        [pscustomobject]@{
            Path = [IO.Path]::GetRelativePath($Plan.Root, $file).Replace('\','/')
            Sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $file -ErrorAction Stop).Hash
        }
    }
}

function Invoke-VerificationCoordinator($Plan, [hashtable] $Arguments, [hashtable] $VerificationProgress) {
    # Some compatibility runners inherit the launcher switch and take no arguments.
    $Offline = $true
    $parameters = @{ Inputs = $Arguments }
    if ($Plan.CaseId) { $parameters.CaseId = $Plan.CaseId }
    $command = $Plan.Coordinator
    $originalPath = Get-Location
    $modules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
    try {
        $response = & $command @parameters
        if (!$?) { throw 'Coordinator exited unsuccessfully.' }
    } finally {
        Set-Location -LiteralPath $originalPath.Path
        [Environment]::SetEnvironmentVariable('PSModulePath', ($modules ?? [NullString]::Value), 'Process')
    }
    Assert-SuiteResult -Plan $Plan -Result $response
    $response
}

function Write-VerificationRecord([string] $File, $Value) {
    $json = ConvertTo-Json -InputObject $Value -Depth 12 -ErrorAction Stop
    $stream = [IO.File]::Open($File, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($json)
        $stream.Write($bytes, 0, $bytes.Length)
    } finally { $stream.Dispose() }
}

function Invoke-VerificationBatch([object[]] $Plans, [string] $Route, [hashtable] $Inputs, [string] $InputDigest) {
    $ErrorActionPreference = 'Stop'
    if (!$Plans.Count) { throw 'A verification batch cannot be empty.' }
    Assert-VerificationInputs $Plans $Inputs
    $prepared = @(foreach ($plan in $Plans) {
        $given = if ($Inputs.ContainsKey($plan.Name)) { $Inputs[$plan.Name] } else { @{} }
        Get-VerificationArguments $plan $given
    })
    $receiptDirectory = New-VerificationRun -Area validation
    $cancelFile = Join-Path $receiptDirectory 'CANCEL'
    $entries = @(foreach ($plan in $Plans) {
        [ordered]@{
            suite = $plan.Name
            scope = if ($plan.CaseId) { 'case' } else { 'suite' }
            requested = @($plan.Cases.Id)
            sources = @(Get-VerificationSources $plan)
            startedUtc = $null
            finishedUtc = $null
            completed = @()
            observationsAvailable = $false
            observed = @()
            scratch = $null
            result = 'unstarted'
        }
    })
    $record = [ordered]@{
        schema = 1
        run = [IO.Path]::GetFileName($receiptDirectory)
        route = $Route
        offline = $true
        inputFileSha256 = $InputDigest
        startedUtc = [datetime]::UtcNow.ToString('o')
        finishedUtc = $null
        selections = $entries
        result = 'incomplete'
    }
    Write-VerificationRecord (Join-Path $receiptDirectory 'plan.json') $record
    Write-Host "Verification record in $receiptDirectory"
    Write-Host "To stop before the next selection, create $cancelFile"
    try {
        for ($index = 0; $index -lt $Plans.Count; $index++) {
            $plan = $Plans[$index]
            $entry = $entries[$index]
            $progress = @{ Root = $plan.Root; CaseId = $plan.CaseId; Observed = [Collections.Generic.List[string]]::new() }
            $label = if ($plan.CaseId) { "$($plan.Name)/$($plan.CaseId)" } else { $plan.Name }
            # This explicit signal never reads the project's coordination records.
            if (Test-Path -LiteralPath $cancelFile -ErrorAction Stop) {
                $record.result = 'cancelled'
                throw "Verification cancelled before $label."
            }
            try {
                $before = $entry.sources | ConvertTo-Json -Compress
                $current = Get-VerificationSources $plan | ConvertTo-Json -Compress
                if (Test-Path -LiteralPath $cancelFile -ErrorAction Stop) {
                    $record.result = 'cancelled'
                    throw "Verification cancelled before $label."
                }
                $entry.startedUtc = [datetime]::UtcNow.ToString('o')
                $entry.result = 'fail'
                if ($before -cne $current) { throw 'Registered inputs changed before dispatch.' }
                $verified = Invoke-VerificationCoordinator $plan $prepared[$index] $progress
                if ($before -cne (Get-VerificationSources $plan | ConvertTo-Json -Compress)) {
                    throw 'Registered inputs changed while running.'
                }
                $entry.completed = @($verified.Cases.Id)
                $entry.result = 'pass'
                Write-Host "PASS $($entry.scope) $label ($($entry.completed.Count)/$($entry.requested.Count))"
            } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
                $entry.result = 'cancelled'
                $record.result = 'cancelled'
                throw
            } catch {
                if ($record.result -ceq 'cancelled') { throw }
                $entry.result = 'fail'
                $location = if ($plan.CaseId) { $plan.Cases[0].File } else { $plan.Coordinator }
                throw "$label [$location] $($_.Exception.Message)"
            } finally {
                if ($entry.result -cne 'unstarted') {
                    $entry.finishedUtc = [datetime]::UtcNow.ToString('o')
                    $entry.observationsAvailable = [bool]$progress.Scratch
                    $entry.observed = $progress.Observed.ToArray()
                    $entry.scratch = $progress.Scratch
                    Write-VerificationRecord (Join-Path $receiptDirectory "selection-$index.json") $entry
                }
            }
        }
        # A later coordinator can invalidate an earlier selection even after its own check.
        for ($index = 0; $index -lt $Plans.Count; $index++) {
            $before = $entries[$index].sources | ConvertTo-Json -Compress
            if ($before -cne (Get-VerificationSources $Plans[$index] | ConvertTo-Json -Compress)) {
                throw "Registered inputs changed after $($Plans[$index].Name) [$($Plans[$index].Coordinator)]."
            }
        }
        $record.result = 'pass'
    } catch {
        if ($record.result -cne 'cancelled') { $record.result = 'fail' }
        throw
    } finally {
        $record.finishedUtc = [datetime]::UtcNow.ToString('o')
        Write-VerificationRecord (Join-Path $receiptDirectory 'result.json') $record
    }
}
