#Requires -Version 7.2
param([string] $Producer, [Collections.Generic.List[object]] $Observed)
$suite = 'impairment'
$fixture = @{
    Rows = 'identity delay loss jitter duplicate reorder combined all-lost repeat-and-loss-ledger consumer-delivery empty duplicate-input-id invalid-input-id invalid-seed invalid-threshold negative-delay' -split ' '
}
Invoke-FixtureProducer $Producer $observed
Confirm-FixtureRows $suite @($fixture.Rows | ForEach-Object { "PASS $_" }) ($observed.ToArray())
foreach ($case in $fixture.Rows) { "PASS $suite/$case" }
