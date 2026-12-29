#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

Assert-SourceFile 'tools/live/scenarios/first-playable.psd1'
Assert-SourceFile 'tools/live/scenarios/plan.ps1'
Assert-SourceFile 'tools/live/scenarios/input.ps1'
Assert-SourceFile 'tools/live/session/trial-anchor.ps1'
Assert-SourceFile 'tools/live/session/trial-application-plan.ps1'
Assert-SourceFile 'tools/live/session/retained-trial-plan.ps1'
Assert-SourceFile 'tools/live/trial-mismatch-release.ps1'
Assert-SourceFile 'tools/live/session/trial-selection.ps1'
Assert-SourceFile 'tools/live/session/trial-handoff.ps1'
Assert-SourceFile 'tools/live/session/managed-trial-observers.ps1'
Assert-SourceFile 'tools/live/session/trial-public-finish.ps1'
Assert-SourceFile 'tools/live/session/trial-launcher-closure.ps1'
