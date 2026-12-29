# Preserve links to native producer receipts in the master batch's isolated
# output. Never write over a launcher receipt or grant an interrupted run credit.
function Save-NativeSuiteEvidence($Plan, $Result) {
    Assert-SuiteResult $Plan $Result
    $progress = Get-Variable -Name verificationProgress -ValueOnly -ErrorAction Ignore
    if ($progress -isnot [hashtable] -or $progress.Root -cne $Plan.Root -or $progress.CaseId -cne $Plan.CaseId) {
        return
    }
    . "$PSScriptRoot/../suite-runner.ps1"
    $outputRoot = New-VerificationRun -Area testing
    $progress.Scratch = [IO.Path]::GetFileName($outputRoot)
    foreach ($row in $Result.Cases) {
        $folder = (New-Item -Path $outputRoot -Name $row.Id -ItemType Directory -ErrorAction Stop).FullName
        $row | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $folder 'result.json') -Encoding utf8
        $progress.Observed.Add($row.Id)
    }
}
