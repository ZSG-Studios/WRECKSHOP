param([string] $Leg)
$required = @{FirstTick=100;FinalTick=157}
$mode = if ($leg -ceq 'zero') { 'GameplayZero' } else { 'GameplayImpaired' }
$records = @(
    @{role='Host';identity=8;authority='host.trace.jsonl.authority.jsonl';stop='Clean';exit=0;exitedAt='fixture'},
    @{role='A';identity=9;stop='Clean';exit=0;exitedAt='fixture'},
    @{role='B';identity=10;stop='Clean';exit=0;exitedAt='fixture'}
)
$context = @{mode=$mode;identity=7;active=@{};paths=@{logs=$scratch};children=@(
    $records | ForEach-Object { @{record=$_} }
)}
$capture = @(
    @{kind='authorityCapture';schemaVersion=1;runId=7;sessionId=7;process=8},
    @{kind='laneCommit';tick=157;sequence=1;snapshotStatus='observed';snapshot=@{bodyId=22}},
    @{kind='gameplayTrialEnd';tick=157;finalTick=157;sequence=2;leg=$leg;result='finished'},
    @{kind='end';complete=$true;stopComplete=$true;lastTick=157;attempted=2;written=2;droppedRecords=0;incompleteTicks=0;workerTelemetryDrops=0}
)
$path = Join-Path $scratch 'host.trace.jsonl.authority.jsonl'
$text = (($capture | ForEach-Object { $_ | ConvertTo-Json -Depth 5 -Compress }) -join [char]10) + [char]10
[IO.File]::WriteAllText($path,$text)
