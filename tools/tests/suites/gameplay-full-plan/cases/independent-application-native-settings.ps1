param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
$opened=ConvertTo-FullDisplayNormalizationReview $bytes $externalPin $planBytes $launch
$review=$opened.FullDisplayReview
$result=Open-LiveFullDisplayReview $launch $closed $plan $review
if ((ConvertTo-LiveDisplayPlanCanonical $result.Application | ConvertTo-Json -Depth 20 -Compress) -cne
    (ConvertTo-LiveDisplayPlanCanonical $applicationFixture.Application | ConvertTo-Json -Depth 20 -Compress)) {
    throw 'Independently acquired Full Application did not cross the closed review intact.'
}
$bridgeSettings=Confirm-LiveFullDisplaySettingsEvidence $result.Application $applicationFixture.Binding $applicationFixture.Journal
if ($bridgeSettings.Native.sequence -ne 6 -or $bridgeSettings.Accepted.viewer_b -ne 72) {
    throw 'Closed review did not retain the original native accepted settings.'
}
'PASS: independent Full Plan and Application reach the existing native settings validator.'
