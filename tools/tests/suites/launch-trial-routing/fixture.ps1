. "$PSScriptRoot/../../../live/trial-stage.ps1"

# Synthetic paths only. Derive each leg from this case's isolated root.
$root = $CaseRoot
$build = Join-Path $root '.data/build'
$zero = Get-LiveTrialRoute $build 'GameplayZero' '2026-12-29_00-00-00-gameplay-zero'
$impaired = Get-LiveTrialRoute $build 'GameplayImpaired' '2026-12-29_00-00-00_02-gameplay-impaired'
function New-StageDeclaration($Route) {
    $data = [ordered]@{
        trial = Get-LiveTrialStageFields $Route
        programs = @(foreach ($role in $Route.Programs.Keys) {
            @{ role = $role; workspacePath = [IO.Path]::GetRelativePath($root, $Route.Programs[$role]).Replace('\', '/') }
        })
    }
    $data | ConvertTo-Json -Depth 6 -Compress | ConvertFrom-Json -AsHashtable
}
function Assert-Refused([string] $Message, [scriptblock] $Action) {
    try { & $Action } catch {
        if ($_.Exception.Message -ceq $Message) { return }
        throw
    }
    throw "Unexpected acceptance: $Message"
}
