#Requires -Version 7.2
param([string] $Producer, [Collections.Generic.List[object]] $Observed)
$suite = 'pins'
$fixture = @{ Summary = '^Live pin fixture cases passed: .+$' }
Invoke-FixtureProducer $Producer $observed
Confirm-SummaryFixture $suite $fixture $observed
