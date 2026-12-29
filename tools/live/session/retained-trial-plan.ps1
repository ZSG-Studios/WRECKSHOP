#Requires -Version 7.2

# The caller loads the reviewed SV48, ordinary planner, TI56 and RP39 modules.
# AuthorityPath and ReviewedAnchor refer to the same independently pinned closed capture.
function New-LiveRetainedTrialPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $RepositoryRoot,
        [Parameter(Mandatory)][string] $Mode,
        [Parameter(Mandatory)][string] $RunName,
        [Parameter(Mandatory)][Collections.IDictionary] $Pins,
        [Parameter(Mandatory)][Collections.IDictionary] $VerifiedStage,
        [Parameter(Mandatory)][string] $AuthorityPath,
        [Parameter(Mandatory)][Collections.IDictionary] $ReviewedAnchor,
        [Parameter(Mandatory)][string] $ScratchDirectory
    )

    $root = [IO.Path]::GetFullPath($RepositoryRoot)
    $null = Get-LiveTrialRoute (Join-Path $root '.data/build') $Mode $RunName
    $path = Join-Path $root 'tools/live/scenarios/first-playable.psd1'
    if ($Pins.ScenarioSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        (Get-LivePinFile $path).Sha256 -cne $Pins.ScenarioSha256) {
        throw 'Pinned first-playable scenario differs'
    }
    $scenario = Import-PowerShellDataFile -LiteralPath $path
    foreach ($name in 'Run','Session','HostProcess','WorkerProcess','Tick','SourceSequence','SourceByteOffset','SourceByteLength') {
        if (!(Test-LiveTrialAnchorInteger $ReviewedAnchor[$name])) { throw "Missing reviewed native anchor field: $name" }
    }
    $read = @{
        AuthorityPath=$AuthorityPath; Run=$ReviewedAnchor.Run; Session=$ReviewedAnchor.Session
        HostProcess=$ReviewedAnchor.HostProcess; WorkerProcess=$ReviewedAnchor.WorkerProcess; ExactRow=$ReviewedAnchor
    }
    $anchorSource = Read-LiveTrialHostAnchor @read

    # Same non-variant lead as the ordinary launcher, applied to the retained tick.
    $lead = [Math]::Max(2700, [int]$scenario.MinimumAnchorLeadTicks)
    $anchor = Get-LiveScenarioTick $anchorSource.Tick $lead
    $null = Get-LiveScenarioTick $anchor 869
    $plan = New-LiveScenarioPlan -Scenario $scenario -Pins $Pins -ScratchDirectory $ScratchDirectory -AnchorTick $anchor
    $argsForTrial = @{
        RepositoryRoot=$root; Mode=$Mode; RunName=$RunName; Plan=$plan
        Pins=$Pins; VerifiedStage=$VerifiedStage; AnchorObservation=$anchorSource
    }
    $trial = New-LiveTrialApplicationPlan @argsForTrial
    $source = [ordered]@{
        Run=[long]$anchorSource.Run; Session=[long]$anchorSource.Session
        HostProcess=[long]$anchorSource.HostProcess; WorkerProcess=[long]$anchorSource.WorkerProcess
        Tick=[long]$anchorSource.Tick; SourceSequence=[long]$anchorSource.SourceSequence
    }
    [ordered]@{
        Runnable=$false
        Proposal=[ordered]@{
            Mode=$trial.Mode; Source=$source; AnchorTick=[long]$anchor
            SegmentTick=[long]$trial.SegmentTick; FinalTick=[long]$trial.FinalTick
        }
        MinimumAnchorLeadTicks=$lead
        NativeRowLocator=[ordered]@{
            SourceByteOffset=$anchorSource.SourceByteOffset; SourceByteLength=$anchorSource.SourceByteLength
        }
        TrialPlan=$trial
    }
}
