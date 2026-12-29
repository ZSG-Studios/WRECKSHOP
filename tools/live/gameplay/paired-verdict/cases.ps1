#Requires -Version 7.2
param([Parameter(Mandatory)][string]$Scratch)
# Synthetic inputs only. Expand the reviewed inert pair into temporary files.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/tuple.ps1"
$root=(New-Item -ItemType Directory -Path (Join-Path $Scratch ("synthetic-"+[guid]::NewGuid()))).FullName
function Save-SH29Fixture($name,$text) {
    $path=Join-Path $root $name
    [IO.File]::WriteAllText($path,$text)
    @{Path=$path;Sha256=(Get-FileHash -LiteralPath $path).Hash}
}
function Save-SH29Json($name,$value) {
    Save-SH29Fixture $name (ConvertTo-Json -InputObject $value -Depth 64 -Compress)
}
function Expect-SH29Failure($message,[scriptblock]$action) {
    try { & $action | Out-Null } catch {
        if ($_.Exception.Message.Contains($message)) {return}
        throw
    }
    throw "Expected refusal: $message"
}
$pins=@{
    Manifest='0AD1718397D8EE3D82B5D3C5AE254543ADA0EF258128AA3A726A5DACA3528240'
    References='0958881855E93684804FDDEBCEFDABBB567AD57E95D32EB983388BB6B994CC0A'
    zero='22A7A4AE376A175E45D8E5ED791A718BA763D83B69FC7F894EFF7A9F61DD192A'
    impaired='E4745B6E2ADA2B9412B9BF3B94F9DF8E99B15E91092E54140CBED3D284782749'
}
$f=@{}
foreach ($key in $pins.Keys) {
    $f[$key]=Read-EV47PinnedDocument "$PSScriptRoot/../paired-fixtures/positive/$key.json" $pins[$key] $key
}
$legs=@{}
foreach ($leg in 'zero','impaired') {
    $bundle=$f[$leg]
    $plan=$f.Manifest[$leg]
    $refs=$f.References[$leg]
    $files=@{}
    $launch=@{}
    foreach ($k in 'Profile','Feature','ProtocolSchema','SegmentAnchorTick','Launcher','Origins','Identity','ClientA','ClientB') {
        $launch[$k]=$bundle[$k]
    }
    $launch.Worker=$bundle.WorkerStreams[0]
    $launch.Offers=@(foreach ($i in 0..4) {
        $tick=$plan.Anchor+$i
        @{Action='right';QASourceTick=$tick;LastOfferConfirmedTick=$tick;EligibleTick=$tick-4;TargetTick=$tick+12}
    })
    foreach ($role in 'A','B','Authority','Worker') {
        if ($role -in 'A','B') {
            $client=$launch["Client$role"]
            $text=$client.Lines -join [Environment]::NewLine
            $client.Remove('Lines')
        } else {
            $rows=if ($role -eq 'Authority') {$bundle.AuthorityCapture} else {$launch.Worker.rows}
            if ($role -ceq 'Worker') {
                $rows=@($rows)+@{
                    kind='worker_footer';schemaVersion=1;pid=$launch.Worker.pid;incarnation=$launch.Worker.incarnation
                    attemptedRecords=$rows.Count;writtenRecords=$rows.Count;droppedRecords=0;complete=$true
                }
            }
            $text=@(foreach ($row in $rows) {ConvertTo-Json -InputObject $row -Compress -Depth 64}) -join [Environment]::NewLine
        }
        $files[$role]=Save-SH29Fixture "$leg-$role" ($text+[Environment]::NewLine)
        # Re-encoded inert originals only. Do not rewrite ordinal references.
        $launch.Origins[$role].Sha256=$files[$role].Sha256
        $plan.Originals[$role]=$files[$role].Sha256
        $refs.Originals[$role]=$files[$role].Sha256
    }
    $launch.Worker.Remove('rows')
    $files.Manifest=Save-SH29Json "$leg-plan" $plan
    $files.References=Save-SH29Json "$leg-refs" $refs
    $files.Launch=Save-SH29Json "$leg-launch" $launch
    $legs[$leg]=$files
}
Expect-SH29Failure 'zero unavailable: Missing selected Host finish' { New-SH29GameplayTuple $legs "$root/out" }
foreach ($leg in 'zero','impaired') {
    $part=New-SH29Leg $leg $legs[$leg]
    foreach ($role in 'Host','A','B') {
        if ($part.Projection.Coverage[$role].Count -ne 58) { throw 'Missing samples' }
    }
}
$bad=$legs.zero.Clone()
$bad.A=$legs.impaired.A
Expect-SH29Failure 'zero A original pin mismatch' { New-SH29Leg zero $bad }
$bad=$legs.zero.Clone()
$m=Read-EV47PinnedDocument $bad.Launch.Path $bad.Launch.Sha256 'synthetic'
$m.Launcher.Remove('TerminalComplete')
$bad.Launch=Save-SH29Json 'missing-terminal' $m
Expect-SH29Failure 'missing reviewed launcher TerminalComplete' { New-SH29Leg zero $bad }
$bad=$legs.zero.Clone()
$ref=$f.References.zero
$ref.HostInputCollected.Sequences[0]=999999
$bad.References=Save-SH29Json 'wrong-callback-ordinal' $ref
Expect-SH29Failure 'Independent native Collect inventory differs' { New-SH29Leg zero $bad }
$local=@{Run=171;Session=172;Process=83;Lines=@(
    'unrelated retained line'
    'client_trial_occurrence event=0 epoch=4 sequence=2 target_tick=1012 formation_ref=1 occurrence_ref=11 kind=original completion_ordinal=Some(1) result=appended'
    'client_trial_source_end segment_tick=1000 mode=authored ledger=observed app_exit_ok=true pf1_closed=Some(true) formations=1 occurrences=1 pending=0 not_appended=0 missing_formations=4 unsubmitted_originals=0 unmatched_rows=0 formation_failures=0 unavailable_pairs=0 unmatched_completions=0 locally_accounted=false'
)}
$read=Read-LiveTrialLocalOccurrenceEvidence $local zero
if ($read.Rows[0].SourceLine -ne 2 -or $read.SourceLine -ne 3 -or $read.Rows[0].OccurrenceRef -ne 11 -or
    $read.Accounted -or $read.Losses -ne 1) { throw 'Lineage or incomplete ledger changed' }
$local.Lines=$local.Lines[0..1]
if (Read-LiveTrialLocalOccurrenceEvidence $local zero) { throw 'Unexpected ledger without terminal' }
$bad=$legs.zero.Clone()
$bad.Remove('Launch')
Expect-SH29Failure 'zero missing closed Launch file or independent SHA256' {New-SH29Leg zero $bad}

$zero=$legs.zero; $impaired=$legs.impaired
foreach ($case in @(
    @{Name='same leg other role';Key='A';Entry=$zero.B;Error='zero A original pin mismatch'},
    @{Name='other leg role';Key='A';Entry=$impaired.A;Error='zero A original pin mismatch'},
    @{Name='other leg independent references';Key='References';Entry=$impaired.References;Error='zero Authority original pin mismatch'},
    @{Name='missing authority';Key='Authority';Entry=$null;Error='zero missing closed Authority file or independent SHA256'}
)) {
    $files=$zero.Clone()
    $files[$case.Key]=$case.Entry
    $message=try { $null=New-SH29Leg zero $files; 'accepted' } catch {$_.Exception.Message}
    if (!$message.Contains($case.Error)) {throw "$($case.Name) => $message"}
    "$($case.Name) => $message"
}

# Vary original worker bytes and provide fresh synthetic cross-document hashes.
# Keep the separate stale-digest refusal apart from parser/accounting refusals.
function Copy-SH29WorkerRow($Row,[string]$Key,$Value) {
    $copy=[ordered]@{}
    foreach ($name in $Row.Keys) { $copy[$name]=$Row[$name] }
    $copy[$Key]=$Value
    $copy
}

function New-SH29WorkerCase($Original,[string]$Name,[object[]]$Rows,[switch]$WithoutTerminalLf) {
    $files=$Original.Clone()
    $text=@(foreach ($row in $Rows) {ConvertTo-Json -InputObject $row -Depth 64 -Compress}) -join [char]10
    if (!$WithoutTerminalLf) { $text += [char]10 }
    $files.Worker=Save-SH29Fixture "$Name-worker.log" $text
    foreach ($key in 'Manifest','References','Launch') {
        $doc=Read-EV47PinnedDocument $Original[$key].Path $Original[$key].Sha256 "$Name $key"
        if ($key -ceq 'Launch') { $doc.Origins.Worker.Sha256=$files.Worker.Sha256 }
        else { $doc.Originals.Worker=$files.Worker.Sha256 }
        $files[$key]=Save-SH29Json "$Name-$key" $doc
    }
    $files
}

foreach ($leg in 'zero','impaired') {
    $original=$legs[$leg]
    $rows=Read-SH29Lines $original.Worker Worker
    $completions=@($rows[0..($rows.Count-2)])
    $footer=$rows[-1]
    $part=New-SH29Leg $leg $original
    $result=$part.Bundle.WorkerStreams[0].rows
    if ((ConvertTo-Json -InputObject $result -Depth 64 -Compress) -cne
        (ConvertTo-Json -InputObject $completions -Depth 64 -Compress) -or
        (Get-FileHash -LiteralPath $original.Worker.Path).Hash -cne $original.Worker.Sha256) {
        throw "$leg changed original bytes or projected completion rows"
    }
    "PASS $leg original worker bytes and completions preserved"
    $bad=[ordered]@{
        missing=@{Rows=$completions;Error='Missing complete final worker footer'}
        duplicate=@{Rows=$completions+@($footer,$footer);Error='Unexpected row before final worker footer'}
        midstream=@{Rows=@($footer)+$completions;Error='Missing complete final worker footer'}
        dropped=@{Rows=$completions+@(Copy-SH29WorkerRow $footer droppedRecords 1);Error='Incomplete producer accounting'}
        wrongTotal=@{Rows=$completions+@(Copy-SH29WorkerRow $footer writtenRecords ($completions.Count+1));Error='Incomplete producer accounting'}
        wrongPid=@{Rows=$completions+@(Copy-SH29WorkerRow $footer pid ($footer.pid+1));Error='Worker footer differs in pid'}
    }
    $wrongSequence=@($completions)
    $wrongSequence[0]=Copy-SH29WorkerRow $completions[0] sequence 2
    $bad.sequence=@{Rows=$wrongSequence+@($footer);Error='Missing or repeated producer sequence'}
    foreach ($name in $bad.Keys) {
        $fixture=New-SH29WorkerCase $original "$leg-$name" $bad[$name].Rows
        Expect-SH29Failure $bad[$name].Error { New-SH29Leg $leg $fixture }
        "PASS $leg worker $name refused"
    }
    $unterminated=New-SH29WorkerCase $original "$leg-unterminated" $rows -WithoutTerminalLf
    Expect-SH29Failure 'Incomplete observation log line' {
        Read-ObservationLog $root ([IO.Path]::GetFileName($unterminated.Worker.Path))
    }
    Expect-SH29Failure 'Incomplete observation log line' { New-SH29Leg $leg $unterminated }
    "PASS $leg correctly pinned worker footer without terminal LF refused by both readers"
    $stale=New-SH29WorkerCase $original "$leg-stale" $rows
    [IO.File]::AppendAllText($stale.Worker.Path," ")
    Expect-SH29Failure 'Worker original bytes differ' { New-SH29Leg $leg $stale }
    "PASS $leg stale worker bytes refused"
}
