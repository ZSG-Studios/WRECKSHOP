#Requires -Version 7.2
param([string] $Producer, [Collections.Generic.List[object]] $Observed)
$suite = 'graph'
$fixture = @{
    Rows = 'graphs-and-type-only-origins proc-macro-rows-and-origins proc-macro-malformed-row proc-macro-vendored-origin-refused empty-graph truncated-depth forbidden-closure client-control-missing registry-bevy-refused opposite-role-refused missing-protocol-feature protocol-match protocol-mismatch protocol-missing' -split ' '
}
Invoke-FixtureProducer $Producer $observed
Confirm-FixtureRows $suite @($fixture.Rows | ForEach-Object { "PASS $_" }) ($observed.ToArray())
foreach ($case in $fixture.Rows) { "PASS $suite/$case" }
