# Data-only routing for the development gameplay trial.
function Get-LiveTrialRoute([string] $BuildRoot, [string] $Mode, [string] $RunName) {
    $labels = @{ GameplayZero = 'gameplay-zero'; GameplayImpaired = 'gameplay-impaired' }
    if ($Mode -cnotin 'GameplayZero', 'GameplayImpaired') { throw 'Unknown gameplay trial mode.' }
    $label = $labels[$Mode]
    if ($RunName -cnotmatch ('\A\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}(?:_\d{2,})?-' + $label + '\z')) {
        throw 'Gameplay trial run label does not match its mode.'
    }
    $root = Join-Path $BuildRoot 'live/gameplay-trial'
    [ordered]@{
        Mode = $Mode
        Feature = 'gameplay-trial'
        ProjectSchema = 3
        FinalOffset = 57
        Programs = [ordered]@{
            client = Join-Path $root 'client/wreckshop.exe'
            server = Join-Path $root 'server/wreckshop.exe'
            worker = Join-Path $root 'server/wreckshop-worker.exe'
        }
        MismatchSchema = 4
        MismatchClient = Join-Path $root 'client/wreckshop-client-incompatible.exe'
    }
}

function Get-LiveTrialStageFields($Route) {
    [ordered]@{
        mode = $Route.Mode
        feature = $Route.Feature
        projectSchema = $Route.ProjectSchema
        finalOffset = $Route.FinalOffset
    }
}

function Assert-LiveTrialStageFields([string] $Root, $Manifest, $Route) {
    if (!$Route) {
        if ($Manifest.Contains('trial')) { throw 'A gameplay trial stage requires explicit trial mode.' }
        return
    }
    $expected = Get-LiveTrialStageFields $Route
    $observed = $Manifest.trial
    if ($observed -isnot [Collections.IDictionary] -or $observed.Count -ne $expected.Count -or
        $observed.mode -isnot [string] -or $observed.mode -cne $expected.mode -or
        $observed.feature -isnot [string] -or $observed.feature -cne $expected.feature -or
        $observed.projectSchema -isnot [long] -or $observed.projectSchema -ne $expected.projectSchema -or
        $observed.finalOffset -isnot [long] -or $observed.finalOffset -ne $expected.finalOffset) {
        throw 'Gameplay trial stage identity differs from its selected mode.'
    }
    if ($Manifest.programs.Count -ne $Route.Programs.Count) { throw 'Unexpected gameplay trial role entries.' }
    foreach ($role in $Route.Programs.Keys) {
        $records = @($Manifest.programs | Where-Object role -CEQ $role)
        $relative = [IO.Path]::GetRelativePath($Root, $Route.Programs[$role]).Replace('\', '/')
        if ($records.Count -ne 1 -or $records[0].workspacePath -cne $relative) {
            throw "Gameplay trial $role must use its published role path."
        }
    }
}

function Get-LiveTrialProfile($Route, [string] $Root) {
    $paths = @(
        'tools/live/scenarios/first-playable.psd1'
        'tools/live/scenarios/plan.ps1'
        'tools/live/scenarios/input.ps1'
        'tools/live/scenarios/supplemental-gameplay.ps1'
        'tools/tests/multiplayer/supplemental-gameplay-vectors.psd1'
        'tools/live/trial-stage.ps1'
        'tools/live/session.ps1'
        'tools/live/session/processes.ps1'
        'tools/live/session/observations.ps1'
        'tools/live/session/trial-anchor.ps1'
        'tools/live/session/trial-application-plan.ps1'
        'tools/live/session/retained-trial-plan.ps1'
        'tools/live/trial-mismatch-release.ps1'
        'tools/live/session/trial-selection.ps1'
        'tools/live/session/trial-handoff.ps1'
        'tools/live/session/managed-trial-observers.ps1'
        'tools/live/session/trial-public-finish.ps1'
        'tools/live/session/trial-launcher-closure.ps1'
        'tools/live/trace.ps1'
        'tools/live/observations.ps1'
    )
    $rows = foreach ($path in $paths) {
        $file = Get-LivePinFile (Join-Path $Root $path)
        if (!$file.Length) { throw "Empty gameplay trial profile input: $path" }
        [ordered]@{ Path = $path; Length = $file.Length; Sha256 = $file.Sha256 }
    }
    $profile = [ordered]@{
        Mode = $Route.Mode
        Feature = $Route.Feature
        ProjectSchema = $Route.ProjectSchema
        FinalOffset = $Route.FinalOffset
        Files = @($rows)
    }
    $profileText = $profile | ConvertTo-Json -Depth 6 -Compress
    $profile.Add('SupplementalGameplayProfileSha256',
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($profileText))))
    $profile
}
