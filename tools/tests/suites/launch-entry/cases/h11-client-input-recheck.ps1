#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../../../../live/session/h11-collection.ps1"
# The synthetic plan and fake role calls have no process, file or connection side effects.
$ctx = @{
    mode='H11'; H11StartupData=@{Selection=@{HostProcess=11; ClientAProcess=12; SetupReviewRef='review'}}
    children=@(@{record=@{role='Host';attempt=1;identity=11}}); phases=@(@{tick=20;process=12})
    paths=@{testing=$CaseRoot;validation=$CaseRoot}
}
function Wait-LiveAnchorSource { 10L }
function New-LiveScenarioPlan {
    param($Scenario,$Pins,$ScratchDirectory,$AnchorTick)
    @{
        Steps=@(@{Action='Start';Role='A';Player='A';Attempt=1;Script='original-input';ScriptSha256=('A'*64)},
            @{Action='Wait';Signal='a-baseline'})
        Signals=@{
            'a-baseline'=@{Kind='FirstBaseline';SourceRole='A';ByTick=40}
            'tail'=@{Kind='ConfirmedTick';SourceRole='Host';Tick=2800L}
        }
    }
}
function Write-LiveMaterializedPlan { 'B'*64 }
function Start-LiveSessionClient($Context,$Role,$Player,$Attempt,$ScriptPath,$Digest) {
    $Context.launched = @($Role,$Attempt,$ScriptPath,$Digest)
}
function Wait-LiveSignal {}
function Get-LiveHostTick { 21L }
function Get-LivePreStartWaitSeconds { 80 }
function Stop-LiveRole {}
$collection = Invoke-LiveH11OriginalCollection $ctx @{MinimumAnchorLeadTicks=300} @{ScenarioSha256=('C'*64)}
$start = $collection.Plan.Steps[1]
if ($start.Script -cne 'original-input' -or $start.ScriptSha256 -cne ('A'*64) -or
    ($ctx.launched -join '|') -cne (@($start.Role,$start.Attempt,$start.Script,$start.ScriptSha256) -join '|')) {
    throw 'H11 omitted or substituted the launched client input during final recheck.'
}
$source = Get-Content -LiteralPath "$PSScriptRoot/../../../../live/session.ps1" -Raw
if ($source -cnotmatch 'H11\s*\{\s*''windows-live-h11''\s*\}' -or
    !$source.Contains('(Get-FileHash -LiteralPath $step.Script).Hash -cne $step.ScriptSha256')) {
    throw 'H11 is missing its own collection scope or the terminal script recheck.'
}
