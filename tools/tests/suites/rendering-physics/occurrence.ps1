$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$updates[1].h11BeginQpc=700L
$updates[1].h11ResumeQpc=1000L
$scope=@{DomainRef='synthetic-qpc';UpdateRef='synthetic-update-source';ClientRef='synthetic-client-source';ExtractionRef='synthetic-extraction';ObservationRef=$control.ObservationRef}
$witness=$scope+$(@{Run=90;Session=92;AuthorityProcess=3;ClientProcess=4;StallUpdate=5;ClientFrame=77
    ConfirmedTick=59;FrameSequence=2;ConfirmationSequence=1;ExtractionLine=1})
$native=@(
    @{kind='capture';role='client';schemaVersion=1;runId=90;sessionId=92;process=4},
    @{kind='link';phase='clientConfirmed';sequence=1;elapsedNs=5;tick=59;epoch=1;frame=77;h11Qpc=710},
    @{kind='frame';frame=77;sequence=2;elapsedNs=6;confirmedTick=59;epoch=1;h11Qpc=800;appIntervalNs=@{value=16666667}},
    @{kind='end';attempted=2;written=2;droppedRecords=0}
)
$extract='client_render_extraction bevy_frame=197 screen=Movement epoch=Some(1) confirmed_tick=Some(59) owner=None pf1_frame=Some(77) pf1_status=queued h11_extract_qpc=900'
