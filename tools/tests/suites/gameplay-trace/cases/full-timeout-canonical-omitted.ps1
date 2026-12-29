param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-canonical-omitted';reason='canonical Full crash-away expiry';change={
        param($row,$fresh,$rows,$fixture)
        $fixture.Launcher.mode='Full'
        $fixture.Plan.Signals.Remove('away')
        $fixture.Launcher.phases=@($fixture.Launcher.phases[0..3])
        $fixture.Expected.Samples=@($fixture.Expected.Samples[0..2])+@($fixture.Expected.Samples[4])
    }}
'full-timeout-canonical-omitted'
