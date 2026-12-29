#Requires -Version 7.2
param([string] $Producer, [Collections.Generic.List[object]] $Observed)
$suite = 'compare'
$fixture = @{
    Rows = 'positive missing duplicate wrong-tick cross-session wrong-body wrong-epoch reused-clean-process aliased-clean-process reused-process hidden-position-leak hidden-contact-cue wrong-owner partial-effect rejoin-cue repeat-contact bad-number loss missing-loss-accounting wrong-platform' -split ' '
}
Invoke-FixtureProducer $Producer $observed
Confirm-FixtureRows $suite @($fixture.Rows | ForEach-Object { "PASS $_" }) ($observed.ToArray())
foreach ($case in $fixture.Rows) { "PASS $suite/$case" }
