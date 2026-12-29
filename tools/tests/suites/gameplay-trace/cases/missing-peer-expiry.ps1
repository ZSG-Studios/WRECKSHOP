param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='missing-peer-expiry';reason='Missing observed old-peer expiry'; change={
        param($f)
        $f.Plan.Signals.crash=@{Kind='ConfirmedTickAfterPeerExpiry';SourceRole='Host';Tick=4
            RequiresPeerExpiry=@{Player='B';Attempt=2;ProcessRole='BClean';TimeoutSeconds=10;BeforeTick=4}}
        $f.Launcher.phases[3]=@{signal='crash';role='Host';attempt=1;process=101;log='host.trace.jsonl';line=5;tick=4}
    }}
'missing-peer-expiry'
