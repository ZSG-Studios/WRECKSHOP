param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../common.ps1"
. "$tools/live/scenarios/d29-plan.ps1"
. "$tools/live/session/d29-control-exercise.ps1"
. "$tools/live/session/full-display-review.ps1"

$directory = New-DisplayScenarioScratch FullDisplay
$projection = New-LiveD29ScenarioProjection -ReviewedCase FullDisplay -Pins (New-DisplayFixturePins) `
    -ScratchDirectory $directory.Path -AnchorTick 4000 -IsolatedFixture:$directory.Isolated
$bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $projection.Plan -Depth 50 -Compress))
$sha = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
$launcher = @{mode='Full';sessionId=9;anchorTick=4000;anchorSourceTick=1300;anchorLeadTicks=2700;materializedPlanSha256=$sha}
$receipt = @{mode='Full';materializedPlanSha256=$sha}
$review = @{PlanBytes=$bytes;PlanSha256=$sha;OriginalPlan=$projection.OriginalPlan;ControlExercise='FullDisplay'}
$opened = Open-LiveFullDisplayReview $launcher $receipt $projection.Plan $review
if (!$opened.SplitDisplay -or $opened.Plan.Steps.Count -ne 44 -or $opened.Plan.ProtectedControls.Count -ne 8 -or
    $opened.BindingPlan.Steps.Count -ne 46 -or $opened.BindingPlan.ProtectedControls.Count -ne 10 -or
    $projection.OriginalPlan.Contains('FullDisplay') -or $opened.PlanSha256 -cne $sha) {
    throw 'Split execution plan and original binding were conflated'
}
# D29 exercises binding at the schedule guard. Exercise the independently
# pinned byte intake here, including an array with exactly one valid plan.
$read = { Open-LiveFullDisplayReview $launcher $receipt $projection.Plan $review }
foreach ($field in @(
    @{ Object=$launcher; Name='materializedPlanSha256' }
    @{ Object=$receipt; Name='materializedPlanSha256' }
    @{ Object=$review; Name='PlanSha256' }
)) {
    $field.Object[$field.Name] = @($sha)
    Assert-DisplayRefusal $read 'Missing independently reviewed closed Full display intake'
    $field.Object[$field.Name] = $sha
}
$wrapped = [Text.Encoding]::UTF8.GetBytes('[' + [Text.Encoding]::UTF8.GetString($bytes) + ']')
$review.PlanBytes = $wrapped
Assert-DisplayRefusal $read 'plan bytes differ from the independent pin'
$wrappedPin = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($wrapped))
$review.PlanSha256 = $launcher.materializedPlanSha256 = $receipt.materializedPlanSha256 = $wrappedPin
Assert-DisplayRefusal $read 'Expected one closed Full display plan object'
'PASS closed display binds original 46 steps and retains 44 execution steps'
