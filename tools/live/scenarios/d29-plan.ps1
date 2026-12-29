#Requires -Version 7.2
. "$PSScriptRoot/plan.ps1"
. "$PSScriptRoot/full-display.ps1"

# Preview the two public plans on the original frozen materialization. This does
# not authorize or select either runner. Retain the original control timing in
# the denial leg and use the native per-player schedule in the display leg.
function Get-LiveD29SplitSchedule([hashtable]$Scenario, [hashtable]$OriginalPlan) {
    $split = $Scenario.DisplaySeparation
    $names = @('position-hidden','contact-hidden','grants-restored')
    $prior = @('movement-denied','position-hidden','contact-hidden')
    if ($split -isnot [hashtable] -or $split.Subject -cne 'per-player-display' -or
        $split.SeparateSubject -cne 'addon-read-denial' -or
        $split.ResumeMovementBefore -isnot [int] -or $split.ResumeMovementBefore -ne 1280 -or
        $split.DisplayFences -isnot [array] -or $split.DisplayFences.Count -ne 3 -or
        $split.DenialControls -isnot [array] -or ($split.DenialControls -join '|') -cne ($names -join '|')) {
        throw 'Invalid or incomplete D29 separation fixture'
    }

    $anchor = $OriginalPlan.AnchorTick
    $display = New-LiveFullDisplaySchedule $OriginalPlan $anchor
    for ($i=0; $i -lt $names.Count; $i++) {
        $fence = $split.DisplayFences[$i]
        $request = $display.Requests[$i]
        if ($fence -isnot [hashtable] -or $fence.Step -cne $request.Step -or
            $fence.Prior -cne $prior[$i] -or $fence.Sample -cne $names[$i] -or
            $fence.Wake -isnot [int] -or $fence.Before -isnot [int] -or
            (Get-LiveScenarioTick $anchor $fence.Wake) -ne $request.WakeTick -or
            (Get-LiveScenarioTick $anchor $fence.Before) -ne $request.BeforeTick) {
            throw 'D29 separation changed a reviewed display fence'
        }
    }
    $denial = @($OriginalPlan.Steps | Where-Object { $_.Action -ceq 'Control' -and $_.Control -cin $names })
    if (($denial.Control -join '|') -cne ($names -join '|') -or
        @($denial | Where-Object { $_.Provider -cne 'Daybreak' }).Count -ne 0 -or
        ($OriginalPlan.ProtectedControls -join '|') -cne
            ((@($OriginalPlan.Steps | Where-Object Action -CEQ 'Control').Control) -join '|')) {
        throw 'D29 original denial controls missing or displaced'
    }
    @{
        Display = @{
            Subject = $split.Subject
            Steps = @($OriginalPlan.Steps | Where-Object { $_.Action -cne 'Control' -or $_.Control -cnotin $names })
            Signals = $OriginalPlan.Signals
            Scripts = $OriginalPlan.Scripts
            ProtectedControls = @($OriginalPlan.ProtectedControls | Where-Object { $_ -cnotin $names })
            Schedule = $display
            # The removed position control formerly re-enabled movement after
            # movement-denied. The actual reviewed owner must supply this fact.
            ResumeMovementBeforeTick = Get-LiveScenarioTick $anchor $split.ResumeMovementBefore
        }
        AddonDenial = @{
            Subject = $split.SeparateSubject
            Controls = $denial
            # The owner supplies a distinct original and matched input/reply evidence
            # for the denied contact and after restoration. No display verdict here.
            BeginOffset = 1361
            AcknowledgementDeadlineOffset = 1376
        }
    }
}

# The startup owner supplies the independently reviewed case. No role or
# execution is selected here. Ordinary callers retain New-LiveScenarioPlan.
function New-LiveD29ScenarioProjection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object] $ReviewedCase,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Pins,
        [Parameter(Mandatory)][string] $ScratchDirectory,
        [Parameter(Mandatory)][ValidateRange(1,[long]::MaxValue)][long] $AnchorTick,
        [switch] $IsolatedFixture
    )
    if ($ReviewedCase -isnot [string] -or $ReviewedCase -cnotin 'FullDisplay','AddonDenial') {
        throw 'Require one explicitly reviewed D29 exercise'
    }
    $source = Join-Path $PSScriptRoot 'first-playable.psd1'
    $mapping = Join-Path $PSScriptRoot 'd29-map.psd1'
    if ((Get-FileHash -LiteralPath $source).Hash -cne '71925F8791A25B3FFA221246EC30FD965DDEBFB7650C060CAA31BABE9C72CCC7' -or
        (Get-FileHash -LiteralPath $mapping).Hash -cne '49C0AF6B165AACD0A3B114179E892C09DA1BFF6C4115098447DDF4E957395838') {
        throw 'D29 original scenario or separation map differs'
    }
    $scenario = Import-PowerShellDataFile -LiteralPath $source
    $map = Import-PowerShellDataFile -LiteralPath $mapping
    $fixture = @{}
    if ($IsolatedFixture) { $fixture.FixtureCase = $ReviewedCase }
    $original = New-LiveScenarioPlan $scenario $Pins $ScratchDirectory $AnchorTick @fixture
    $exercise = Select-LiveD29ControlExercise -Case $ReviewedCase -Scenario ($scenario + $map) -OriginalPlan $original
    if ($exercise.Case -cne $ReviewedCase -or $exercise.Plan.D29Exercise -cne $ReviewedCase -or
        $exercise.ClaimsOnly -ne $true -or $exercise.RequiresIndependentOriginalSelection -ne $true) {
        throw 'D29 public exercise does not match the reviewed case'
    }
    # Preserve the original planner array shape after the detached case copy.
    $exercise.Plan.Steps = @($exercise.Plan.Steps)
    $exercise.Plan.ProtectedControls = @($exercise.Plan.ProtectedControls)
    $exercise.Plan.BlankSteps = @($exercise.Plan.BlankSteps)
    $exercise.OriginalPlan = $original
    $exercise
}
