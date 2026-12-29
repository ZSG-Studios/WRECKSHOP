#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../live/trial-stage.ps1"

$root = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'wreckshop-trial-routing-fixture')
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

$cases = [ordered]@{
    'zero-route' = {
        Assert-LiveTrialStageFields $root (New-StageDeclaration $zero) $zero
        if ($zero.Feature -cne 'gameplay-trial' -or $zero.ProjectSchema -ne 3 -or $zero.FinalOffset -ne 57) {
            throw 'Wrong zero policy.'
        }
    }
    'impaired-route' = {
        Assert-LiveTrialStageFields $root (New-StageDeclaration $impaired) $impaired
        if ($impaired.Mode -cne 'GameplayImpaired' -or $impaired.FinalOffset -ne 57) { throw 'Wrong impaired selection.' }
    }
    'separate-mismatch' = {
        if ($zero.MismatchSchema -ne 4 -or $zero.MismatchClient -ceq $zero.Programs.client -or
            $zero.MismatchClient -cnotlike '*gameplay-trial*' -or
            $zero.MismatchClient -cin $zero.Programs.Values) { throw 'Mismatch role leaked into collection.' }
    }
    'ordinary-stage' = {
        Assert-LiveTrialStageFields $root @{ programs = @() } $null
    }
    'wrong-label' = {
        Assert-Refused 'Gameplay trial run label does not match its mode.' {
            Get-LiveTrialRoute $build 'GameplayZero' '2026-12-29_00-00-00-gameplay-impaired'
        }
    }
    'label-collision' = {
        Assert-Refused 'Gameplay trial run label does not match its mode.' {
            Get-LiveTrialRoute $build 'GameplayZero' '2026-12-29_00-00-00-lookalike-gameplay-zero'
        }
    }
    'wrong-mode-case' = {
        Assert-Refused 'Unknown gameplay trial mode.' {
            Get-LiveTrialRoute $build 'gameplayzero' '2026-12-29_00-00-00-gameplay-zero'
        }
    }
    'cross-leg' = {
        Assert-Refused 'Gameplay trial stage identity differs from its selected mode.' {
            Assert-LiveTrialStageFields $root (New-StageDeclaration $zero) $impaired
        }
    }
    'ordinary-client' = {
        $manifest = New-StageDeclaration $zero
        $manifest.programs[0].workspacePath = '.data/build/live/client/wreckshop.exe'
        Assert-Refused 'Gameplay trial client must use its published role path.' {
            Assert-LiveTrialStageFields $root $manifest $zero
        }
    }
    'ordinary-worker' = {
        $manifest = New-StageDeclaration $zero
        $manifest.programs[2].workspacePath = '.data/build/live/server/wreckshop-worker.exe'
        Assert-Refused 'Gameplay trial worker must use its published role path.' {
            Assert-LiveTrialStageFields $root $manifest $zero
        }
    }
    'duplicate-role' = {
        $manifest = New-StageDeclaration $zero
        $manifest.programs[2] = $manifest.programs[1]
        Assert-Refused 'Gameplay trial server must use its published role path.' {
            Assert-LiveTrialStageFields $root $manifest $zero
        }
    }
    'missing-trial-selection' = {
        Assert-Refused 'A gameplay trial stage requires explicit trial mode.' {
            Assert-LiveTrialStageFields $root (New-StageDeclaration $zero) $null
        }
    }
    'mismatch-schema-in-leg' = {
        $manifest = New-StageDeclaration $zero
        $manifest.trial.projectSchema = [long]4
        Assert-Refused 'Gameplay trial stage identity differs from its selected mode.' {
            Assert-LiveTrialStageFields $root $manifest $zero
        }
    }
    'wrong-final-offset' = {
        $manifest = New-StageDeclaration $zero
        $manifest.trial.finalOffset = [long]56
        Assert-Refused 'Gameplay trial stage identity differs from its selected mode.' {
            Assert-LiveTrialStageFields $root $manifest $zero
        }
    }
}
foreach ($case in $cases.GetEnumerator()) {
    & $case.Value
    "PASS $($case.Key)"
}
