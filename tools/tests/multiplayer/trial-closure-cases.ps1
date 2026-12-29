#Requires -Version 7.2
$ErrorActionPreference='Stop'

$tools = (Resolve-Path -LiteralPath "$PSScriptRoot/../..").Path
. "$tools/live/trace.ps1"
. "$tools/live/session/observations.ps1"
. "$tools/live/session/trial-public-finish.ps1"
. "$tools/live/session/trial-launcher-closure.ps1"
$root = Split-Path -Parent $tools
$scratch = Join-Path $root ".data/tmp/trial-closure-$([Guid]::NewGuid().ToString('N'))"
$null = New-Item -ItemType Directory -Path $scratch

function Assert-ClosureRefusal([string] $Name, [string] $Message, [scriptblock] $Action) {
    try { & $Action | Out-Null }
    catch { if ($_.Exception.Message -clike $Message) { "PASS $Name"; return }; throw }
    throw "Unexpected trial closure success: $Name"
}

Assert-ClosureRefusal 'missing-managed-companion' '*Get-LiveManagedTrialNativeObservation*' {
    Assert-LiveTrialLauncherCompanions
}
function Get-LiveManagedTrialNativeObservation { throw 'An inert test must never invoke the managed provider.' }
Assert-ClosureRefusal 'missing-bound-companion' '*Get-LiveManagedTrialHostReceipt*' {
    Assert-LiveTrialLauncherCompanions
}

$required = @{FirstTick=100;FinalTick=157}
foreach ($leg in 'zero','impaired') {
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
    $closed = Resolve-LiveTrialLauncherClosure $context $required
    if (!$closed.Finish.AuthorityClosed -or $closed.Finish.Leg -cne $leg -or
        $closed.Finish.LaneCommitSequence -ne 1 -or $closed.Finish.SourceSequence -ne 2 -or
        $closed.AuthoritySha256 -cne (Get-FileHash -LiteralPath $path).Hash) {
        throw "Unexpected $leg closed authority proof."
    }
    "PASS $leg-closed-finish"

    if ($leg -ceq 'zero') {
        $context.active.B=@{}
        Assert-ClosureRefusal 'live-recipient' '*all three owned clean exits*' { Resolve-LiveTrialLauncherClosure $context $required }
        $context.active.Remove('B')
        $records[2].exit='0'
        Assert-ClosureRefusal 'untyped-recipient-exit' '*all three owned clean exits*' { Resolve-LiveTrialLauncherClosure $context $required }
        $records[2].exit=0
        [IO.File]::WriteAllText($path,(($capture[0..2] | ForEach-Object { $_ | ConvertTo-Json -Depth 5 -Compress }) -join [char]10)+[char]10)
        Assert-ClosureRefusal 'prefix-without-footer' '*footer unavailable*' { Resolve-LiveTrialLauncherClosure $context $required }
        [IO.File]::WriteAllText($path,$text.TrimEnd([char]10))
        Assert-ClosureRefusal 'incomplete-final-line' '*incomplete row*' { Resolve-LiveTrialLauncherClosure $context $required }
    }
}

. "$tools/live/gameplay/readers.ps1"
$baselineBundle = @{SegmentAnchorTick=900; OriginalLogs=@{}; AuthorityCapture=@()}
$baselineContext = @{mode='GameplayZero'; identity=7; active=@{}; paths=@{logs=$scratch}; children=@(); phases=@()}
foreach ($role in 'A','B') {
    $suffix = $role.ToLowerInvariant()
    $process = if ($role -ceq 'A') { 9 } else { 10 }
    $tick = if ($role -ceq 'A') { 100 } else { 105 }
    $owner = if ($role -ceq 'B') { 31 }
    $ownerText = if ($owner) { "Some($owner)" } else { 'None' }
    $record = @{role=$role;attempt=1;identity=$process;log="client-$suffix.log";trace="client-$suffix.trace.jsonl";baselineEpoch=$process;stop='Clean'}
    $phase = @{role=$role;attempt=1;process=$process;log=$record.log;line=2;tick=$tick;epoch=$process;signal="supplemental-$suffix-baseline"}
    $header = @{kind='capture';schemaVersion=1;role='client';runId=7;sessionId=7;process=$process}
    $stdout = @(
        'before'
        "client_observation local_us=1 epoch=$process tick=$tick body_id=22 position_mm=[-100, 0, 0] owner=$ownerText revision=0 contacts=0 baseline=true"
        "client_view phase=movement local_us=2 epoch=$process tick=$tick body_id=22"
    )
    $baselineContext.children += @{record=$record}
    $player = if ($role -ceq 'A') { 31 } else { 32 }
    $baselineBundle.OriginalLogs[$role] = $record.log
    $baselineBundle["Client$role"] = @{Run=7;Session=7;Process=$process;Player=$player;Peer=$player+10;Epoch=$process;Lines=$stdout}
    $baselineBundle.AuthorityCapture += @(
        @{kind='admittedPeer';epoch=$process;player=$player;peer=$player+10;tick=$tick-1;sequence=2*$process}
        @{kind='publishState';epoch=$process;peer=$player+10;tick=$tick;sequence=2*$process+1
            state=@{bodyId=22;owner=$owner;revision=0;contacts=0;positionMm=@(-100,0,0)}}
    )
    $baselineContext.phases += $phase
    [IO.File]::WriteAllLines((Join-Path $scratch $record.log),[string[]]$stdout)
    [IO.File]::WriteAllLines((Join-Path $scratch $record.trace),[string[]]@(($header | ConvertTo-Json -Compress)))
}
foreach ($mode in 'GameplayZero','GameplayImpaired') {
    $baselineContext.mode = $mode
    $baselines = Resolve-LiveTrialLauncherBaselines $baselineContext
    if ($baselines.A.Record.identity -ne 9 -or $baselines.A.Phase.line -ne 2 -or $baselines.A.Header.process -ne 9 -or
        $baselines.B.Record.identity -ne 10 -or $baselines.B.Phase.tick -ne 105 -or $baselines.B.Header.process -ne 10) {
        throw "Unexpected original paired $mode baselines."
    }
    $baselineBundle.Launcher = (ConvertTo-Json -InputObject @{Baselines=$baselines} -Depth 10 -Compress) | ConvertFrom-Json -AsHashtable
    Assert-SH32Baselines $baselineBundle @{Body=22}
    "PASS $mode-original-baselines"
}
$phaseB = $baselineContext.phases[1]
$baselineContext.phases = @($baselineContext.phases[0])
Assert-ClosureRefusal 'missing-original-phase' '*one original role and phase for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
$baselineContext.phases += @($phaseB,$phaseB)
Assert-ClosureRefusal 'duplicate-original-phase' '*one original role and phase for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
$baselineContext.phases = @($baselineContext.phases[0],$phaseB)
$phaseB.line = 1
Assert-ClosureRefusal 'wrong-original-stdout-line' '*differs from the original stdout for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
$phaseB.line = 2
$recordB = $baselineContext.children[1].record
$recordB.attempt = 2
Assert-ClosureRefusal 'replacement-attempt' '*registration differs for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
$recordB.attempt = 1
$traceB = Join-Path $scratch $recordB.trace
$traceA = Join-Path $scratch $baselineContext.children[0].record.trace
[IO.File]::WriteAllText($traceB,[IO.File]::ReadAllText($traceA))
Assert-ClosureRefusal 'wrong-original-capture-header' '*capture identity differs for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
$baselineContext.mode = 'Full'
Assert-ClosureRefusal 'ordinary-mode-has-no-selected-baselines' '*closed gameplay trial*' { Resolve-LiveTrialLauncherBaselines $baselineContext }

& "$tools/live/gameplay/tests/controls.ps1" -Scratch $scratch

# Original terminal receipt, launcher and authority projection controls.
& {
    function Save-Document($Path,$Value) {
        [IO.File]::WriteAllText($Path,(ConvertTo-Json -InputObject $Value -Depth 24 -Compress))
        @{Path=$Path;Sha256=(Get-FileHash -LiteralPath $Path).Hash}
    }
    function Publish-Documents($f) {
        $f.LauncherFile=Save-Document "$($f.Root)/launcher.json" $f.Launcher
        $f.Receipt.launcherSha256=$f.LauncherFile.Sha256
        $f.ReceiptFile=Save-Document "$($f.Root)/receipt.json" $f.Receipt
    }
    function New-Case([string]$Leg) {
        $id=if($Leg -ceq 'zero'){100L}else{300L}
        $mode=if($Leg -ceq 'zero'){'GameplayZero'}else{'GameplayImpaired'}
        $anchor=if($Leg -ceq 'zero'){188L}else{1188L}
        $end=if($Leg -ceq 'zero'){1057L}else{2057L}
        $label="synthetic-$Leg"
        $root=(New-Item -ItemType Directory "$scratch/data-$Leg-$([guid]::NewGuid().ToString('N'))").FullName
        $leaf='host.trace.jsonl.authority.jsonl'
        $authority=@(
            @{kind='authorityCapture';schemaVersion=1;runId=$id;sessionId=$id;process=$id+1}
            @{kind='laneCommit';sequence=1;tick=$end;snapshotStatus='observed';snapshot=@{fixture='native'}}
            @{kind='gameplayTrialEnd';sequence=2;leg=$Leg;tick=$end;finalTick=$end;result='finished'}
            @{kind='end';complete=$true;stopComplete=$true;lastTick=$end;attempted=2;written=2;droppedRecords=0;incompleteTicks=0;workerTelemetryDrops=0}
        )
        $path="$root/$leaf"
        $jsonLines=@($authority | ForEach-Object {ConvertTo-Json -InputObject $_ -Depth 12 -Compress})
        [IO.File]::WriteAllText($path,($jsonLines -join "`n")+"`n")
        $original=@{Path=$path;Sha256=(Get-FileHash $path).Hash}
        $baselines=@{}
        foreach($role in 'A','B'){
            $baselines[$role]=@{Record=@{role=$role};Phase=@{signal="synthetic-$role"};Header=@{kind='capture'}}
        }
        $processes=@(
            @{role='Host';identity=$id+1;stop='Clean';exit=0;exitedAt='synthetic';authority=$leaf}
            @{role='A';identity=$id+2;stop='Clean';exit=0;exitedAt='synthetic'}
            @{role='B';identity=$id+3;stop='Clean';exit=0;exitedAt='synthetic'}
        )
        $f=@{
            Root=$root;AuthorityFile=$original
            Reviewed=@{Leg=$Leg;Run=$id;Host=$id+1;RunId=$label;LauncherAnchor=$anchor;PlanSha256='F'*64}
            Launcher=@{schemaVersion=1;mode=$mode;runId=$label;sessionId=$id;anchorTick=$anchor;materializedPlanSha256='F'*64;processes=$processes;trialHandoff=@{
                status='host-bound';mode=$mode;run=$label;NormalIdentitySetup=$true;DeadlinesMet=$true;TerminalComplete=$true
                authorityLog=$leaf;authoritySha256=$original.Sha256;Baselines=$baselines
                observedFinish=@{Kind='gameplayTrialEnd';Run=$id;Session=$id;HostProcess=$id+1;Mode=$mode;Leg=$Leg
                    Tick=$end;FinalTick=$end;SourceSequence=2;LaneCommitSequence=1;Result='finished';AuthorityClosed=$true}
            }}
            Receipt=@{run=$label;mode=$mode;sessionId=$id;result='pass';exitCode=0;evidenceLayer='gameplay-trial-launcher-collection';launcher='launcher.json';materializedPlanSha256='F'*64}
        }
        Publish-Documents $f
        $f
    }
    function Read-Case($f) { Read-LiveTrialLauncherDescriptor $f.ReceiptFile $f.LauncherFile $f.AuthorityFile $f.Reviewed }
    function Refusal($name,$message,[scriptblock]$action){
        $actual=try{$null=& $action;'accepted'}catch{$_.Exception.Message}
        if(!$actual.Contains($message)){throw "$name expected $message, observed $actual"}
        "PASS $name"
    }
    foreach($leg in 'zero','impaired'){
        $f=New-Case $leg
        $value=Read-Case $f
        $end=if($leg -ceq 'zero'){1057L}else{2057L}
        if(!$value.TerminalComplete -or $value.observedFinish.FinalTick -ne $end -or $value.Baselines.B.Record.role -cne 'B'){
            throw "$leg descriptor did not preserve original published fields"
        }
        "PASS $leg pinned positive and independent original Host finish"
        $f.Launcher.trialHandoff.observedFinish.SourceSequence=3L
        Publish-Documents $f
        Refusal "$leg genuine Host contradicts fresh launcher pin" 'Selected finish differs in SourceSequence' {Read-Case $f}
        $f.Launcher.trialHandoff.observedFinish.SourceSequence=2L
        $f.Launcher.trialHandoff.TerminalComplete='true'
        Publish-Documents $f
        Refusal "$leg typed terminal flag" 'lacks true TerminalComplete' {Read-Case $f}
        $f.Launcher.trialHandoff.TerminalComplete=$true
        $f.Launcher.trialHandoff.Baselines.Remove('B')
        Publish-Documents $f
        Refusal "$leg absent original B baseline" 'lacks the B baseline projection' {Read-Case $f}
    }
    $zero=New-Case zero
    $impaired=New-Case impaired
    Refusal 'wrong-leg file substitution' 'terminal receipt differs' {
        Read-LiveTrialLauncherDescriptor $zero.ReceiptFile $impaired.LauncherFile $zero.AuthorityFile $zero.Reviewed
    }
    Refusal 'wrong-leg Host source' 'Original Host capture reference differs' {
        Read-LiveTrialLauncherDescriptor $zero.ReceiptFile $zero.LauncherFile $impaired.AuthorityFile $zero.Reviewed
    }
    [IO.File]::AppendAllText($zero.LauncherFile.Path,' ')
    Refusal 'retained launcher changed after pin' 'Independent selected launcher file pin differs' {Read-Case $zero}
    $zero=New-Case zero
    $zero.Reviewed.Leg=@('zero')
    Refusal 'array-wrapped leg' 'exactly one reviewed selected leg' {Read-Case $zero}
}
