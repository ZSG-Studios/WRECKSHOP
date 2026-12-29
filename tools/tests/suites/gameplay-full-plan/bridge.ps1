. "$PSScriptRoot/receipt.ps1"
$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile("$tools/wreckshop.ps1",[ref]$null,[ref]$errors)
if ($errors.Count) { throw 'Installed Full review caller does not parse' }
foreach($name in 'Assert-FullDisplayNormalizationRoute','ConvertTo-FullDisplayNormalizationReview') {
    $fn=$ast.Find({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$false)
    . ([scriptblock]::Create($fn.Extent.Text))
}
$envelope=New-LiveFullDisplayReviewInput $reviewedInputs
if (($envelope.Keys -join '|') -cne 'PlanSha256|OriginalPlan|Expected|AnchorSourceTick|AnchorLeadTicks') {
    throw 'Full review JSON inventory differs.'
}
function Get-EnvelopeBytes($Envelope) { return ,$utf.GetBytes(($Envelope | ConvertTo-Json -Depth 32 -Compress)) }
$applicationFixture=New-DisplaySettingsFixture
$outerEnvelope=@{Plan=$envelope;Application=$applicationFixture.Application}
$bytes=Get-EnvelopeBytes $outerEnvelope
$externalPin=Get-PK39Sha256 $bytes
$planBytes=$prepared.FullDisplayReview.PlanBytes
$plan=ConvertFrom-Json -InputObject ($utf.GetString($planBytes)) -AsHashtable
$launch=@{mode='Full';anchorTick=3000L;anchorSourceTick=300L;anchorLeadTicks=2700L;materializedPlanSha256=$envelope.PlanSha256}
$closed=@{mode='Full';materializedPlanSha256=$envelope.PlanSha256}
