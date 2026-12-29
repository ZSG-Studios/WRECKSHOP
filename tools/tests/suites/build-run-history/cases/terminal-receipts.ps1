# Read the saved status to cover the actual handoff, including native cancellation.
$sourceIdentity = @{ target = 'fixture'; hostOs = 'fixture'; features = 'fixture' }
$startedAt = [DateTime]::UtcNow
$diskSampler = $null
foreach ($case in @(
    @{ Code = 0; Expected = 'pass' }
    @{ Code = 7; Expected = 'fail' }
    @{ Code = 130; Expected = 'interrupted' }
    @{ Code = -1073741510; Expected = 'interrupted' }
    @{ Code = '0'; Expected = 'fail' }
    @{ Code = @(0); Expected = 'fail' }
)) {
    $runId = New-RunId $startedAt @($testSubject) 'exit-code'
    $paths = Get-RunPaths $testSubject
    $receipt = New-RunReceipt $testSubject @('fixture')
    $receipt.result = 'pass'
    $receipt.exitCode = $case.Code
    Write-RunReceipt $paths $receipt
    $saved = Get-Content -LiteralPath "$($paths.validation)/result.json" -Raw | ConvertFrom-Json
    if ($saved.result -cne $case.Expected -or
        ($case.Code -is [int] -and $saved.exitCode -ne $case.Code)) {
        throw "Wrong terminal receipt for $runId"
    }
}
