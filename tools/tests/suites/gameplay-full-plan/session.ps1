function New-ToyFullSession {
    $f = New-DisplaySettingsFixture
    $hostRecord=@{role='Host';identity=100L;stop='Clean';exit=0;exitedAt='synthetic-complete'}
    $selection=@{Mode='Full';ScenarioSha256=('A'*64);Run=9L;Session=9L;HostProcess=100L}
    $native=$f.Journal.Rows[0]; $scheduled=$f.Journal.Rows[1]
    $f.Journal.Rows=@(for($i=1;$i -le 9;$i++){
        if($i -eq 6){$native}elseif($i -eq 9){$scheduled}else{@{kind='laneCommit';sequence=$i}}
    })
    $footer=@{kind='end';complete=$true;stopComplete=$true;incompleteTicks=0;workerTelemetryDrops=0
        attempted=9;written=9;droppedRecords=0}
    $script:closedToy=@{AuthorityHeader=$f.Application.AuthorityHeader;Event=$f.Application.Event;Journal=$f.Journal;Footer=$footer}
    $script:closedCalls=0
    $script:submitCalls=0
    $script:toyTicks = [Collections.Generic.Queue[long]]::new()
    $script:toyTicks.Enqueue(3751L)
    $script:toyTicks.Enqueue(3752L)
    $handoff=@{Selection=$selection;Submit={
        param($Selected,$Request)
        if($Selected.HostProcess -ne 100 -or $Request.expected.viewer_b -ne 72){throw 'Original request changed'}
        $script:submitCalls++
        $Request.expected.viewer_b=999
        $Selected.HostProcess=999
        @{RequestSha256=('B'*64);ReadClosed={$script:closedCalls++;$script:closedToy}}
    }}
    $ctx=@{mode='Full';identity=9L;active=@{};children=@();phases=@();FullDisplayBinding=$f.Binding}
    $ctx.FullDisplaySelection=Confirm-LiveFullDisplayStartup $ctx $handoff ('A'*64)
    $ctx.children=@(@{record=$hostRecord})
    $ctx.active=@{Host=@{record=$hostRecord};B=@{record=@{identity=102L}}}
    $ctx.phases=@(@{signal='b-first-join';attempt=1})
    $f.Binding.Audiences.B.Process=102L
    $ctx.FullDisplayRequest=New-LiveFullDisplayApplicationRequest $f.Binding ('A'*64)
    @{Context=$ctx;Owner=$handoff;Host=$hostRecord}
}
# The real watchdog and Host reader are not called. All observations are inert.
function Assert-LiveTime($Context) {}
function Get-LiveHostTick($Context) { $script:toyTicks.Dequeue() }
function Submit-ToyFull($fixture) {
    $ctx=$fixture.Context
    $ctx.FullDisplaySubmission=Submit-LiveFullDisplaySessionRequest $ctx $ctx.FullDisplayBinding $fixture.Owner.Submit
}
