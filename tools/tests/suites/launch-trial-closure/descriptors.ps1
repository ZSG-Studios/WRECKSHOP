. "$tools/live/gameplay/readers.ps1"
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
