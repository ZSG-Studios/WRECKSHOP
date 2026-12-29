. "$PSScriptRoot/common.ps1"
. "$tools/live/trace.ps1"
. "$tools/live/session/viewer-display.ps1"
. "$tools/live/session/full-display-binding.ps1"
. "$tools/live/session/full-display-review.ps1"

# Independent acquired event, original request, and native journal use the same
# values as the ordinary Full fixture. No launcher or child process is involved.
function New-DisplaySettingsFixture {
    $header=@{kind='authorityCapture';schemaVersion=1;runId=9;sessionId=9;process=100}
    $request=@{schemaVersion=1;mode='Full';scenarioSha256=('A'*64);anchorLeadTicks=2700
        expected=@{run='9';session='9';host=100;viewer_b=72;anchor=3000;fences=@(4280,4360,4440);trigger_ticks=@(4240,4320,4400)}
        admission=@{sequence=4;tick=3750;player=72;peer=12;epoch=2};anchorSource=@{sequence=1;tick=300}}
    $event=@{kind='fullDisplaySettingsApplication';sequence=6;tick=3751;status='accepted'
        requestSha256=('B'*64);scenarioSha256=('A'*64);admissionSequence=4;anchorSourceSequence=1
        accepted=@{run='9';session='9';host=100;viewer_b=72;anchor=3000;fences=@(4280,4360,4440);trigger_ticks=@(4240,4320,4400)}}
    $native=@{kind='viewerDisplaySettings';sequence=6;tick=3751;result='accepted';admissionSequence=4;anchorSourceSequence=1
        sourceSha256=('b'*64);scenarioSha256=('a'*64);viewer=72;anchorTick=3000;bPeer=12;bEpoch=2
        triggerTicks=@(4240,4320,4400);fences=@(4280,4360,4440)}
    @{
        Application=@{Request=$request;RequestSha256=('B'*64);ScenarioSha256=('A'*64);AuthorityHeader=$header.Clone();Event=$event}
        Binding=@{
            Expected=@{run='9';session='9';host=100;viewer_b=72;anchor=3000;trigger_ticks=@(4240,4320,4400);fences=@(4280,4360,4440)}
            Admission=@{run='9';session='9';host=100;player=72;sequence=4;tick=3750}
            Audiences=@{B=@{Role='B';Player=72;Peer=12;Epoch=2;AdmissionSequence=4;AdmissionTick=3750;BaselineTick=3751;BaselinePublication=5}}
            Sources=@{BaseSequence=1;AnchorSourceTick=300;AnchorLeadTicks=2700}
        }
        Journal=@{Header=$header;Rows=@($native,@{kind='viewerDisplayScheduled';sequence=9;player=72;anchorTick=3000
            admissionSequence=4;stagedAfterTick=4240;targetTick=4241;step='hidePosition'})}
    }
}

function New-DisplayClosureFixture {
    $f = New-DisplaySettingsFixture
    $native = $f.Journal.Rows[0]
    $scheduled = $f.Journal.Rows[1]
    $f.Journal.Rows = @(for ($i = 1; $i -le 9; $i++) {
        if ($i -eq 6) { $native } elseif ($i -eq 9) { $scheduled } else { @{kind='laneCommit';sequence=$i} }
    })
    $footer = @{kind='end';complete=$true;stopComplete=$true;incompleteTicks=0;workerTelemetryDrops=0
        attempted=9;written=9;droppedRecords=0}
    $evidence = @{AuthorityHeader=$f.Application.AuthorityHeader;Event=$f.Application.Event
        Journal=$f.Journal;Footer=$footer}
    $hostRecord = @{role='Host';identity=100;stop='Clean';exit=0;exitedAt='synthetic-complete'}
    $context = @{
        children=@(@{record=$hostRecord});active=@{}
        FullDisplaySelection=@{HostProcess=100;ScenarioSha256=$f.Application.ScenarioSha256}
        FullDisplayBinding=$f.Binding
        FullDisplayRequest=$f.Application.Request
        FullDisplaySubmission=@{
            RequestSha256=$f.Application.RequestSha256;EarliestApplicationTick=3751
            ReadClosed={ $evidence }.GetNewClosure()
        }
    }
    @{ Context=$context;Footer=$footer }
}
