# Each case has its own script scope. Only tests that materialize a scenario write files.
$tools = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")

function New-DisplayScenarioScratch([ValidateSet('Readiness','FullDisplay')][string]$FixtureCase) {
    $suite = if ($FixtureCase -ceq 'Readiness') { 'full-display-readiness' } else { 'd29-projection' }
    $isolated = $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process') -or
        $env:WRECKSHOP_FIXTURE_TASK -or $env:WRECKSHOP_FIXTURE_RUN
    if ($isolated) {
        . "$tools/tests/multiplayer/fixture-slot.ps1"
        $path = Get-FixtureScratch 'test-live-fixtures' $suite
    } else {
        $path = Join-Path (Split-Path -Parent $tools) ".data/testing/$suite-$([guid]::NewGuid().ToString('N'))"
    }
    if ($FixtureCase -ceq 'FullDisplay') { $path = Join-Path $path $FixtureCase }
    [void](New-Item -ItemType Directory -Path $path -ErrorAction Stop)
    @{ Path=$path; Isolated=$isolated }
}

function New-DisplayFixturePins {
    $hash = 'A' * 64
    @{ Commit='a' * 40; ProtocolSha256=$hash; HookSha256=$hash
       ArtifactSha256=@{client=$hash;server=$hash;worker=$hash;module=$hash} }
}

function New-DisplayReadinessPlan([hashtable]$Directory) {
    # Leave the planner's clock import in this function scope.
    . "$tools/live/scenarios/plan.ps1"
    $options = @{}
    if ($Directory.Isolated) { $options.FixtureCase = 'Readiness' }
    $scenario = Import-PowerShellDataFile "$tools/live/scenarios/first-playable.psd1"
    New-LiveScenarioPlan $scenario (New-DisplayFixturePins) $Directory.Path 4000 @options
}

function Assert-DisplayRefusal([scriptblock]$Operation, [string]$Diagnostic) {
    try { $null = & $Operation }
    catch {
        if (!$_.Exception.Message.Contains($Diagnostic)) { throw }
        return
    }
    throw "Expected display refusal containing '$Diagnostic'"
}
