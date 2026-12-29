param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-canonical-kind-mislabeled';reason='canonical Full crash-away expiry';change={
        param($row,$fresh,$rows,$fixture)
        $fixture.Plan.Signals['b-crash-away']=@{Kind='ConfirmedTick';SourceRole='Host';Tick=7}
        $fixture.Plan.Signals.Remove('away')
        $fixture.Launcher.phases[-1].signal='b-crash-away'
        $fixture.Expected.Samples[3].Id='b-crash-away'
        $fixture.PeerExpiryReceipt=$null
        $rows.Remove($row)
    }}
'full-timeout-canonical-kind-mislabeled'
