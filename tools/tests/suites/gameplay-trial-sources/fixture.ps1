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

# Dot-source this fixture in a case scope to keep mutations case-local.
$root=$Inputs.CaseDirectory
if ($Inputs.Scratch) {
    $root=(New-Item -ItemType Directory -Path (Join-Path $Inputs.Scratch ("synthetic-"+[guid]::NewGuid()))).FullName
}
$pins=@{
    Manifest='0AD1718397D8EE3D82B5D3C5AE254543ADA0EF258128AA3A726A5DACA3528240'
    References='0958881855E93684804FDDEBCEFDABBB567AD57E95D32EB983388BB6B994CC0A'
    zero='22A7A4AE376A175E45D8E5ED791A718BA763D83B69FC7F894EFF7A9F61DD192A'
    impaired='E4745B6E2ADA2B9412B9BF3B94F9DF8E99B15E91092E54140CBED3D284782749'
}
$f=@{}
foreach ($key in $pins.Keys) {
    $f[$key]=Read-EV47PinnedDocument "$gameplay/paired-fixtures/positive/$key.json" $pins[$key] $key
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
