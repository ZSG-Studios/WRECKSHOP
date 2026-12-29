# No dependency installation may start before recording the missing lockfile.
$root = Join-Path $caseRoot 'site [empty]'
$data = Join-Path $root '.data'
[void][IO.Directory]::CreateDirectory((Join-Path $root 'website'))
$runId = 'missing-lock'
$startedAt = [datetime]::UtcNow
$launcherInvocation = @('tools/wreckshop.ps1', 'website', '-Offline')
$sourceIdentity = @{ target = 'fixture'; hostOs = 'fixture'; features = 'fixture' }
$diskSampler = $null
function New-WebsiteDistribution { throw 'Unexpected website installation.' }
try {
    Build-Website
    throw 'Website build accepted missing package-lock.json.'
} catch {
    if ($_.Exception.Message -notmatch 'package-lock\.json') { throw }
}
$run = Get-RunPaths 'website/build'
$saved = Get-Content -LiteralPath (Join-Path $run.validation 'result.json') -Raw | ConvertFrom-Json
if ($saved.result -cne 'fail' -or $saved.exitCode -ne 1 -or $saved.run -cne $runId -or
    $saved.error -notmatch 'package-lock\.json' -or (Test-Path -LiteralPath $run.testing)) {
    throw 'Website lockfile failure did not leave the expected receipt.'
}
