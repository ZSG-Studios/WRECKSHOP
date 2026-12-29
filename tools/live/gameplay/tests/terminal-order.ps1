#Requires -Version 7.2
$ErrorActionPreference='Stop'
$gameplay=Join-Path $PSScriptRoot '..'
. "$gameplay/readers.ps1"
$fixturePath="$gameplay/occurrence-closure/cases.ps1"
Assert-EV47CodePin $fixturePath '68A09B0F199B3BE48AE74F1CAB7863D8F7AE8A200AAF3E5019C7866E4DBBBA1E'
$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($fixturePath,[ref]$null,[ref]$errors)
if ($errors.Count) { throw 'Fixture parse failed' }
foreach ($name in 'New-RP35Fixture','New-RP45Case') {
    $definition=$ast.Find({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq $name},$false)
    . ([scriptblock]::Create($definition.Extent.Text))
}
foreach ($leg in 'zero','impaired') {
    foreach ($case in 'ordered','premature','string commit sequence','duplicate commit','missing commit') {
        $f=New-RP45Case $leg
        $journal=$f.AuthorityCapture
        $end=$journal[-3]
        $end.finalTick=$f.SegmentAnchorTick+57
        $commit=@($journal | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $end.finalTick })[0]
        if (!$commit) { throw 'Fixture final commit missing' }
        switch ($case) {
            'premature' {
                $ci=[array]::IndexOf($journal,$commit)
                $ei=[array]::IndexOf($journal,$end)
                $commit.sequence,$end.sequence=$end.sequence,$commit.sequence
                $journal[$ci],$journal[$ei]=$end,$commit
                $nativeFixture=New-RP35Fixture $leg
                $nativeFixture.AuthorityCapture=$journal
                $f.Projection=Read-RP21GameplayLeg @nativeFixture
            }
            'string commit sequence' { $commit.sequence=[string]$commit.sequence }
            'duplicate commit' { $f.AuthorityCapture=@($journal[0..($journal.Count-4)])+@($commit.Clone())+@($journal[-3..-1]) }
            'missing commit' { $commit.kind='other' }
        }
        $bundle=$f+@{Leg=$leg}
        try {
            $result=Read-SH29Witness $bundle
            $after=if ($result.Unavailable) { 'unavailable' } else { 'bound' }
        } catch { $after=$_.Exception.Message }
        if ($case -ceq 'ordered') {
            $f.Witness=$result
            if ((Assert-LiveTrialOccurrenceClosure @f).Status -cne 'proved' -or
                $result.HostFinish.LaneCommitSequence -ne $commit.sequence -or
                $result.HostFinish.SourceSequence -ne $end.sequence -or
                $result.HostFinish.FinalTick -ne $end.tick) { throw "$leg witness mismatch" }
        }
        $expected= switch ($case) {
            'ordered' { 'bound' }
            'missing commit' { 'unavailable' }
            default { 'Selected final lane commit shape or order differs' }
        }
        if ($after -cne $expected) { throw "$leg/$case candidate result was $after" }
        "$leg/$case => guarded $after"
    }
}


# Native terminal order is independent of the release and Collect orders.
& {
if (!$Scratch -or !(Test-Path -LiteralPath $Scratch -PathType Container)) {
    throw 'Native terminal order needs the existing synthetic runner scratch directory'
}
$Source=Join-Path $gameplay 'paired-fixtures/positive'
$Output=Join-Path $Scratch "native-terminal-order-$([guid]::NewGuid().ToString('N'))"
$null=New-Item -ItemType Directory -Path $Output
$expected=@{Manifest='0AD1718397D8EE3D82B5D3C5AE254543ADA0EF258128AA3A726A5DACA3528240'
    References='0958881855E93684804FDDEBCEFDABBB567AD57E95D32EB983388BB6B994CC0A'
    zero='22A7A4AE376A175E45D8E5ED791A718BA763D83B69FC7F894EFF7A9F61DD192A'
    impaired='E4745B6E2ADA2B9412B9BF3B94F9DF8E99B15E91092E54140CBED3D284782749'}
function Read-Fixture($Name) {
    $path=Join-Path $Source "$Name.json"
    if ((Get-FileHash -LiteralPath $path).Hash -cne $expected[$Name]) {throw "PK40 fixture pin differs: $Name"}
    Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
}
function Save-Fixture($Directory,$Name,$Value) {
    $Value | ConvertTo-Json -Depth 48 -WarningAction Stop | Set-Content -LiteralPath (Join-Path $Directory "$Name.json") -Encoding utf8NoBOM
}
foreach($case in 'true-order','duplicate','absent','wrong-release','missing-own-collect') {
    $m=Read-Fixture Manifest
    $r=Read-Fixture References
    $x=Read-Fixture impaired
    $moves=[ordered]@{'2006'=2;'2008'=4;'2012'=3;'2013'=0;'2015'=1;'2016'=5}
    $terminals=@{}
    foreach($row in $x.AuthorityCapture) {
        if($row.eventKind -ceq 'queueDisposition') {$terminals[[int]$row.releaseOrdinal]=$row}
    }
    if($terminals.Count -ne 6){throw 'Expected six original terminals'}
    $rows=@(foreach($row in $x.AuthorityCapture) {
        if($row.eventKind -ceq 'queueDisposition'){continue}
        $row
        if($row.kind -ceq 'laneCommit' -and $moves.Contains([string]$row.tick)){
            $id=$moves[[string]$row.tick]
            if($case -ceq 'absent' -and $id -eq 2){continue}
            $terminal=$terminals[$id]
            $terminal.dispositionTick=$row.tick
            if($case -ceq 'duplicate' -and $id -eq 4){
                $terminal=$terminals[2].Clone()
                $terminal.sequence=$terminals[4].sequence
                $terminal.dispositionTick=$row.tick
            }
            if($case -ceq 'wrong-release' -and $id -eq 2){$terminal.occurrenceRef++}
            $terminal
        }
    })
    $order=@($rows | Where-Object eventKind -CEQ queueDisposition)
    if($case -ceq 'true-order' -and (($order.releaseOrdinal -join ',') -cne '2,4,3,0,1,5' -or
        ($order.dispositionTick -join ',') -cne '2006,2008,2012,2013,2015,2016')) {throw 'SV61 order differs'}
    $map=@{}
    for($i=1;$i -lt $rows.Count-1;$i++) {
        $row=$rows[$i];$map[[long]$row.sequence]=[long]$i;$row.sequence=$i
    }
    foreach($row in $rows) {
        foreach($field in 'callbackRef','collectedRef','commitRef') {
            if($row.Contains($field)){$row[$field]=$map[[long]$row[$field]]}
        }
    }
    $x.CallbackInventory=@(foreach($ref in $x.CallbackInventory){$map[[long]$ref]})
    foreach($ref in $r.impaired.Values) {
        if($ref.Process -ne $x.Identity.Host -or !$ref.Contains('Sequences')){continue}
        $ref.Sequences=@(foreach($old in $ref.Sequences){if($map.ContainsKey([long]$old)){$map[[long]$old]}})
    }
    $links=@{}
    foreach($key in $r.impaired.Collected.CallbackLinks.Keys){
        $links[[string]$map[[long]$key]]=$map[[long]$r.impaired.Collected.CallbackLinks[$key]]
    }
    $r.impaired.Collected.CallbackLinks=$links
    if($case -ceq 'missing-own-collect') {
        $collect=$rows | Where-Object { $_.eventKind -ceq 'collected' -and $_.releaseOrdinal -eq 2 }
        $native=$rows[$collect.callbackRef]
        if($native.kind -cne 'host_input_collected'){throw 'Expected actual independent callback for duplicate'}
        $native.kind='absentSyntheticCallback'
    }
    $rows[-1].attempted=$rows.Count-2;$rows[-1].written=$rows.Count-2
    $x.AuthorityCapture=$rows
    $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($rows|ConvertTo-Json -Compress -Depth 48))))
    $x.Origins.Authority.Sha256=$digest;$m.impaired.Originals.Authority=$digest;$r.impaired.Originals.Authority=$digest
    $dir=Join-Path $Output $case
    New-Item -Path $dir -ItemType Directory -ErrorAction Stop | Out-Null
    Save-Fixture $dir Manifest $m;Save-Fixture $dir References $r;Save-Fixture $dir impaired $x

    $paths=@{Manifest="$dir/Manifest.json";References="$dir/References.json";impaired="$dir/impaired.json";zero="$Source/zero.json"}
    $pins=@{}
    foreach($name in $paths.Keys){$pins[$name]=(Get-FileHash -LiteralPath $paths[$name]).Hash}
    if($case -ceq 'true-order'){
        $result=Invoke-EV47GameplayComparison -Paths $paths -ReviewedSha256 $pins
        if($result.Result -cne 'pass' -or ($result.Legs.Leg -join '/') -cne 'impaired/zero' -or
            ($result.Legs.Effects -join '/') -cne '4/5' -or ($result.Legs.SamplesPerRole -join '/') -cne '58/58' -or
            ($result.Legs.CueTick -join '/') -cne '2017/1016' -or ($result.Legs.FinalTick -join '/') -cne '2057/1057'){
            throw 'Observed terminal order paired comparison differs'
        }
        $mBound=Read-EV47PinnedDocument $paths.Manifest $pins.Manifest 'manifest'
        $rBound=Read-EV47PinnedDocument $paths.References $pins.References 'references'
        $xBound=Read-EV47PinnedDocument $paths.impaired $pins.impaired 'impaired'
        $inputs=Get-EV47ProjectionInputs $mBound.impaired $rBound.impaired $xBound impaired
        $projection=Read-RP21GameplayLeg @inputs
        $observed=$projection.Readback.Authority.Dispositions
        if(($observed.Ordinal -join ',') -cne '2,4,3,0,1,5' -or
            ($observed.Tick -join ',') -cne '2006,2008,2012,2013,2015,2016' -or
            ($observed.SourceSequence -join ',') -cne '37,48,54,62,67,71'){
            throw 'Physical terminal order or native source ordinals differ'
        }
        foreach($terminal in $observed){
            $collected=$rows[$terminal.CollectRef]
            $callback=$rows[$terminal.CallbackRef]
            if($collected.eventKind -cne 'collected' -or $collected.releaseOrdinal -ne $terminal.Ordinal -or
                $collected.callbackRef -ne $terminal.CallbackRef -or $callback.kind -cne 'host_input_collected' -or
                $collected.sequence -ge $terminal.SourceSequence){
                throw 'Terminal lost its own original Collect and callback'
            }
        }
        'PASS native terminal order 2,4,3,0,1,5'
        continue
    }
    $expectedReason=switch($case){
        'duplicate' {'Invalid or duplicate terminal release ordinal'}
        'absent' {'Wrong genuine Dispositions count'}
        'wrong-release' {'Trial row lost its actual source formation or occurrence'}
        'missing-own-collect' {'Wrong genuine NativeCollect count'}
    }
    $reason=try{$null=Invoke-EV47GameplayComparison -Paths $paths -ReviewedSha256 $pins;'accepted'}catch{$_.Exception.Message}
    if($reason -cne $expectedReason){throw "Native terminal $case unexpected result: $reason"}
    "PASS native terminal $case refused: $reason"
}
}
