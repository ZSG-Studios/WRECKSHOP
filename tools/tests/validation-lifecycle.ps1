$ErrorActionPreference='Stop'
# Successful test housekeeping only. Keep case data and failure/retention evidence.
$fixtureTmp=[IO.Path]::GetFullPath("$PSScriptRoot/../../.data/tmp")
$fixturePayload=@()
$fixtureJunction=$null
function Assert-FixtureItem([string]$Path,[switch]$File) {
    $full=[IO.Path]::GetFullPath($Path)
    $item=Get-Item -LiteralPath $full -Force
    if($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ($File -and $item.PSIsContainer) -or (!$File -and !$item.PSIsContainer)){throw 'Fixture path is linked or changed'}
    for($dir=[IO.DirectoryInfo]::new((Split-Path -Parent $full));$dir;$dir=$dir.Parent){
        $parent=Get-Item -LiteralPath $dir.FullName -Force
        if(!$parent.PSIsContainer -or $parent.LinkType -or ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Fixture ancestor changed'}
    }
    $item
}
function Register-FixturePayload([string]$Root) {
    $rootItem=Assert-FixtureItem $Root
    if($rootItem.Parent.FullName -ine $fixtureTmp -or
        $rootItem.Name -cnotmatch '\Avalidation-(?:lifecycle|capacity)-synthetic-[a-f0-9]{32}\z'){throw 'Wrong synthetic owner'}
    $files=@(foreach($name in 'fake-xmake.ps1','tools/xmake.ps1','tools/workspace.ps1',
        'tools/windows/validation-lifecycle.ps1','tools/windows/archives.ps1','tools/windows/toolchain.ps1'){
        $file=Assert-FixtureItem (Join-Path $Root $name) -File
        @{name=$name;bytes=$file.Length;ticks=$file.LastWriteTimeUtc.Ticks;sha256=(Get-FileHash -LiteralPath $file.FullName).Hash}
    })
    @{root=$rootItem.FullName;created=$rootItem.CreationTimeUtc.Ticks;files=$files}
}
function Complete-FixturePayload {
    if($fixturePayload.Count -ne 2){Write-Warning 'Synthetic cleanup held: owner records incomplete';return}
    foreach($owner in $fixturePayload){
        $audit=[Collections.Generic.List[object]]::new()
        try{
            $rootItem=Assert-FixtureItem $owner.root
            if($rootItem.Parent.FullName -ine $fixtureTmp -or $rootItem.CreationTimeUtc.Ticks -ne $owner.created){throw 'Synthetic owner changed'}
            if($fixtureJunction -and $fixtureJunction.root -ieq $owner.root){
                # Inspect the junction entry; inspect the sentinel only through its original ordinary path.
                if($fixtureJunction.target -ine (Join-Path $owner.root 'external') -or
                    $fixtureJunction.path -ine (Join-Path $owner.root '.data/tmp/validation-linked/build/excluded/external')){throw 'Wrong recorded junction owner'}
                $target=Assert-FixtureItem $fixtureJunction.target
                $sentinel=Assert-FixtureItem (Join-Path $target.FullName 'sentinel') -File
                $children=@(Get-ChildItem -LiteralPath $target.FullName -Force)
                if($children.Count -ne 1 -or $children[0].Name -cne 'sentinel' -or
                    (Get-FileHash -LiteralPath $sentinel.FullName).Hash -cne $fixtureJunction.sentinelSha256){throw 'Synthetic target or sentinel changed'}
                $null=Assert-FixtureItem (Split-Path -Parent $fixtureJunction.path)
                $entry=Get-Item -LiteralPath $fixtureJunction.path -Force
                if(!$entry.PSIsContainer -or $entry.LinkType -cne 'Junction' -or $entry.CreationTimeUtc.Ticks -ne $fixtureJunction.created -or
                    !($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or @($entry.Target).Count -ne 1 -or
                    [IO.Path]::GetFullPath([string](@($entry.Target)[0])) -ine $target.FullName){throw 'Synthetic junction changed'}
                [IO.Directory]::Delete($entry.FullName,$false)
                if(Test-Path -LiteralPath $entry.FullName){throw 'Junction entry remains'}
                $null=Assert-FixtureItem $target.FullName
                if((Get-FileHash -LiteralPath $sentinel.FullName).Hash -cne $fixtureJunction.sentinelSha256){throw 'Sentinel changed after unlink'}
                $audit.Add(@{path=$fixtureJunction.path;status='junction-entry-unlinked-target-preserved'})
            }
            $markerBytes=[Text.UTF8Encoding]::new($false).GetBytes('called'+[Environment]::NewLine)
            $marker=@{name='bootstrap-called.txt';bytes=$markerBytes.Length;ticks=$null;
                sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($markerBytes))}
            foreach($row in @($owner.files)+@($marker)){
                $path=Join-Path $owner.root $row.name
                if(!(Test-Path -LiteralPath $path)){$audit.Add(@{path=$row.name;status='already-absent'});continue}
                try{
                    $file=Assert-FixtureItem $path -File
                    if($file.Length -ne $row.bytes -or ($row.ticks -and $file.LastWriteTimeUtc.Ticks -ne $row.ticks) -or
                        (Get-FileHash -LiteralPath $path).Hash -cne $row.sha256){throw 'Known payload changed'}
                    [IO.File]::Delete($path)
                    if(Test-Path -LiteralPath $path){throw 'Payload still present'}
                    $audit.Add(@{path=$row.name;status='removed';bytes=$row.bytes;sha256=$row.sha256})
                }catch{$audit.Add(@{path=$row.name;status='held';reason=$_.Exception.Message})}
            }
            foreach($relative in @('','tools','tools/windows')){
                $directory=if($relative){Join-Path $owner.root $relative}else{$owner.root}
                $null=Assert-FixtureItem $directory
                $known=switch($relative){''{@('tools','.data','fixture-cleanup.json')};'tools'{@('windows')};default{@()}}
                if(!$relative -and $fixtureJunction -and $fixtureJunction.root -ieq $owner.root){$known+=@('external')}
                foreach($extra in Get-ChildItem -LiteralPath $directory -Force){
                    if($extra.Name -notin $known){$audit.Add(@{path=$extra.FullName;status='uninspected-retained'})}
                }
            }
            $audit.Add(@{path='.data';status='retained-case-data-diagnostics-provenance'})
            if($fixtureJunction -and $fixtureJunction.root -ieq $owner.root){$audit.Add(@{path='external';status='target-and-sentinel-never-deleted'})}
        }catch{$audit.Add(@{path=$owner.root;status='held';reason=$_.Exception.Message})}
        # Metadata evidence stays outside the retired payload set. No retry or recursive removal.
        $report=Join-Path $owner.root 'fixture-cleanup.json'
        try{
            $rootItem=Assert-FixtureItem $owner.root
            if($rootItem.CreationTimeUtc.Ticks -ne $owner.created){throw 'Owner changed before audit'}
            if(!(Test-Path -LiteralPath $report)){
                $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($audit.ToArray()|ConvertTo-Json -Depth 4))
                $stream=[IO.File]::Open($report,'CreateNew','Write','None')
                try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
            }else{Write-Warning 'Fixture cleanup audit already exists; preserved'}
        }catch{
            Write-Warning 'Fixture cleanup audit held: root unavailable or changed'
            $audit.ToArray()|ConvertTo-Json -Depth 4|Write-Host
        }
        if(@($audit | Where-Object {$_.status -in @('held','uninspected-retained')}).Count){
            Write-Warning "Synthetic cleanup left changed or uninspected items; see $report or captured audit."
        }
        Write-Host "Synthetic payload cleanup recorded at $report; case evidence retained."
    }
}
$f=Join-Path "$PSScriptRoot/../../.data/tmp" ("validation-lifecycle-synthetic-"+[guid]::NewGuid().ToString('N'))
if(Test-Path -LiteralPath $f){throw 'Fresh fixture already exists'}
$lt=Join-Path $f 'tools/windows'
$l=Join-Path $f '.data/tmp/validation-lifecycle'
[void][IO.Directory]::CreateDirectory($lt)
[void][IO.Directory]::CreateDirectory($l)
Copy-Item -LiteralPath "$PSScriptRoot/../xmake.ps1" -Destination "$f/tools/xmake.ps1"
Copy-Item -LiteralPath "$PSScriptRoot/../windows/validation-lifecycle.ps1" -Destination "$lt/validation-lifecycle.ps1"
. "$lt/validation-lifecycle.ps1"
@'
$root=Split-Path -Parent $PSScriptRoot
$defaultData=Join-Path $root '.data'
$validationSlot=[Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')
$data=if($validationSlot){Join-Path $defaultData "tmp/validation-$validationSlot"}else{$defaultData}
$paths=@{xmake=$root}
$toolPackages=@{xmake=@{Probe='fake-xmake.ps1'}}
function Assert-ValidationMain { if(!(Test-Path -LiteralPath "$root/fake-xmake.ps1")){throw 'Wrong synthetic owner'} }
function Assert-ValidationDirectory($p,[switch]$AllowMissing){ if(!$AllowMissing -and !(Test-Path -LiteralPath $p -PathType Container)){throw 'Missing fixture directory'} }
function New-ValidationSlot($Label,$Phase){
    if($env:Q110_INTERRUPT -eq 'yes'){throw 'synthetic registration interrupt'}
    $slot=Join-Path $defaultData "tmp/validation-$Label"
    [void][IO.Directory]::CreateDirectory($slot)
    $rootHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($root.ToUpperInvariant())))
    Write-SlotRecord "$slot/.validation-slot.json" @{schema=1;slot=$Label;ownerRootSha256=$rootHash;phase=$Phase}
}
function Assert-ValidationXmakeArguments($a){if($a.Count -ne 1 -or $a[0] -cnotin @('setup','early','pass','fail')){throw 'Unexpected fake command'}}
function Invoke-InWorkspace([scriptblock]$Action,[switch]$ToolBootstrap){& $Action}
'@ | Set-Content -LiteralPath "$f/tools/workspace.ps1"
'Set-Content -LiteralPath (Join-Path (Get-Location).ProviderPath "bootstrap-called.txt") called' | Set-Content -LiteralPath "$lt/archives.ps1"
'function Install-ToolPackage($Name) {}' | Set-Content -LiteralPath "$lt/toolchain.ps1"
@'
if($args[0] -eq 'l'){ (Get-Location).ProviderPath; exit 0 }
$base=Join-Path (Get-Location).ProviderPath ".data/tmp/validation-$env:WRECKSHOP_VALIDATION_SLOT"
[void][IO.Directory]::CreateDirectory("$base/build/owned")
[void][IO.Directory]::CreateDirectory("$base/logs")
Set-Content -LiteralPath "$base/build/owned/generated.bin" 'test bytes'
Set-Content -LiteralPath "$base/logs/retained.log" 'retained'
Write-Output "fake consumer: $($args[-1])"
if($args[-1] -in 'setup','fail'){exit 7}
exit 0
'@ | Set-Content -LiteralPath "$f/fake-xmake.ps1"
$fixturePayload += Register-FixturePayload $f
function Scope($slot,$job,$phase,$mode='apply',$roots=@('build/owned','cache'),$retain=@()){
    $p=Join-Path $l "$slot.scope.json"
    Write-SlotRecord $p @{slot=$slot;job=$job;phase=$phase;mode=$mode;roots=$roots;retain=$retain}
    (Get-FileHash -LiteralPath $p).Hash
}
function Start-Launcher($arguments,$slot,$job,$scope,$interruption=''){
    $info=[Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
    $info.WorkingDirectory=$f
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    foreach($arg in @('-NoProfile','-NonInteractive','-File',"$f/tools/xmake.ps1")+$arguments){$info.ArgumentList.Add($arg)}
    [void]$info.Environment.Remove('WRECKSHOP_VALIDATION_SLOT')
    if($slot){$info.Environment['WRECKSHOP_VALIDATION_SLOT']=$slot}
    $info.Environment['WRECKSHOP_VALIDATION_JOB']=$job
    $info.Environment['WRECKSHOP_VALIDATION_SCOPE_SHA256']=$scope
    $info.Environment['WRECKSHOP_VALIDATION_PEAK_BYTES']='1024'
    $info.Environment['WRECKSHOP_VALIDATION_FLOOR_BYTES']='0'
    $info.Environment['Q110_INTERRUPT']=$interruption
    $p=[Diagnostics.Process]::Start($info)
    @{p=$p;o=$p.StandardOutput.ReadToEndAsync();e=$p.StandardError.ReadToEndAsync()}
}
function End-Launcher($job,$expected,$needle=''){
    try {
        if(!$job.p.WaitForExit(15000)){ $job.p.Kill($true); throw 'Fake launcher timeout' }
        $log=$job.o.GetAwaiter().GetResult()+$job.e.GetAwaiter().GetResult()
        if(($expected -eq 'pass' -and $job.p.ExitCode) -or ($expected -eq 'fail' -and !$job.p.ExitCode) -or
            ($needle -and $log -notmatch $needle)){ throw "Wrong fake launcher result: $($job.p.ExitCode) $log" }
    } finally { $job.p.Dispose() }
}
End-Launcher (Start-Launcher @('--recover-slot=incomplete') '' '' '') fail 'Use --recover-slot='
if (Test-Path -LiteralPath "$f/bootstrap-called.txt") { throw 'Malformed recovery reached bootstrap' }
'PASS malformed recovery refused before bootstrap'
$a=Scope 'alpha' 'alpha-job' 'empty'
$b=Scope 'bravo' 'bravo-job' 'cache-only'
$pa=Start-Launcher @('--init-slot=alpha','--phase=empty') '' 'alpha-job' $a
$pb=Start-Launcher @('--init-slot=bravo','--phase=cache-only') '' 'bravo-job' $b
End-Launcher $pa pass
End-Launcher $pb pass
'PASS concurrent disjoint allocations'
$c=Scope 'same' 'alpha-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=same','--phase=empty') '' 'alpha-job' $c) fail 'Resolve the previous slot'
End-Launcher (Start-Launcher @('early') 'alpha' 'alpha-job' $a) pass
$ab="$f/.data/tmp/validation-alpha"
if (!(Test-Path "$ab/build/owned/generated.bin") -or (Test-Path "$l/alpha-terminal.json")) { throw 'Early command attempted teardown' }
End-Launcher (Start-Launcher @('--last-consumer','pass') 'alpha' 'alpha-job' $a) pass
if ((Test-Path "$ab/build/owned/generated.bin") -or !(Test-Path "$ab/logs/retained.log")) { throw 'Bad success teardown' }
$ra=Read-SlotRecord "$l/alpha-terminal.json"
if($ra.exit -ne 0 -or $ra.outcome -cne 'passed'){throw 'Bad success receipt'}
End-Launcher (Start-Launcher @('--last-consumer','fail') 'bravo' 'bravo-job' $b) fail 'code 7'
$rb=Read-SlotRecord "$l/bravo-terminal.json"
if($rb.exit -ne 7 -or $rb.outcome -cne 'failed' -or !(Test-Path "$l/bravo.finished.json") -or
    (Test-Path "$f/.data/tmp/validation-bravo/build/owned/generated.bin")){throw 'Bad failure teardown'}
'PASS same job, early reuse, last success and last failure'
$early=Scope 'early-fail' 'early-fail-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=early-fail','--phase=empty') '' 'early-fail-job' $early) pass
End-Launcher (Start-Launcher @('setup') 'early-fail' 'early-fail-job' $early) fail 'code 7'
$rf=Read-SlotRecord "$l/early-fail-terminal.json"
if ($rf.outcome -cne 'failed' -or $rf.exit -ne 7 -or
    (Get-Content -LiteralPath "$l/$($rf.log)" -Raw) -notmatch 'fake consumer: setup' -or
    !(Test-Path "$l/early-fail.finished.json") -or
    (Test-Path "$f/.data/tmp/validation-early-fail/build/owned/generated.bin")) { throw 'Ordinary setup failure was not finalized' }
End-Launcher (Start-Launcher @('early') 'early-fail' 'early-fail-job' $early) fail 'teardown started|finished|Slot teardown'
'PASS ordinary failed setup recorded exit 7, cleaned the slot and blocked the next step'
$o=Scope 'orphan' 'orphan-job' 'missing-archive'
End-Launcher (Start-Launcher @('--init-slot=orphan','--phase=missing-archive') '' 'orphan-job' $o yes) fail 'registration interrupt'
$p=Scope 'retry' 'orphan-job' 'missing-archive'
End-Launcher (Start-Launcher @('--init-slot=retry','--phase=missing-archive') '' 'orphan-job' $p) fail 'Resolve the previous slot'
End-Launcher (Start-Launcher @('--recover-slot=orphan',"--scope-sha256=$o") '' '' '') pass
End-Launcher (Start-Launcher @('--init-slot=retry','--phase=missing-archive') '' 'orphan-job' $p) pass
End-Launcher (Start-Launcher @('early') 'retry' 'orphan-job' $p) pass
Set-Content -LiteralPath "$l/retry.finished.json.interrupted.tmp" '{'
End-Launcher (Start-Launcher @('--recover-slot=retry',"--scope-sha256=$p") '' '' '') pass
$r=Read-SlotRecord "$l/retry-terminal.json"
if($r.outcome -cne 'interrupted' -or $null -ne $r.exit -or !(Test-Path "$l/retry.finished.json")){throw 'Wrong interruption outcome'}
'PASS stale registration and interrupted publication recovery'
$u=Scope 'foreign' 'foreign-job' 'empty' 'apply' @('logs')
End-Launcher (Start-Launcher @('--init-slot=foreign','--phase=empty') '' 'foreign-job' $u) fail 'Unowned cleanup scope'
$v=Scope 'preview' 'preview-job' 'empty' 'preview'
End-Launcher (Start-Launcher @('--init-slot=preview','--phase=empty') '' 'preview-job' $v) pass
End-Launcher (Start-Launcher @('--last-consumer','pass') 'preview' 'preview-job' $v) pass 'held in preview'
if(!(Test-Path "$f/.data/tmp/validation-preview/build/owned/generated.bin") -or (Test-Path "$l/preview.finished.json")){throw 'Preview cleaned data'}
'PASS unowned rejected and preview preserves bytes'
$z=Scope 'linked' 'linked-job' 'empty' 'apply' @('build/owned','cache') @('build/excluded')
End-Launcher (Start-Launcher @('--init-slot=linked','--phase=empty') '' 'linked-job' $z) pass
End-Launcher (Start-Launcher @('early') 'linked' 'linked-job' $z) pass
$external=Join-Path $f 'external'
[void][IO.Directory]::CreateDirectory($external)
Set-Content -LiteralPath "$external/sentinel" 'external'
$linkedBase="$f/.data/tmp/validation-linked"
[void][IO.Directory]::CreateDirectory("$linkedBase/build/excluded")
$alias="$linkedBase/build/excluded/external"
try { [void](New-Item -ItemType Junction -Path $alias -Target $external) }
catch { throw "Link fixture is required: $($_.Exception.Message)" }
$fixtureJunction=@{root=[IO.Path]::GetFullPath($f);path=[IO.Path]::GetFullPath($alias);
    created=(Get-Item -LiteralPath $alias -Force).CreationTimeUtc.Ticks;
    target=[IO.Path]::GetFullPath($external);sentinelSha256=(Get-FileHash -LiteralPath "$external/sentinel").Hash}
End-Launcher (Start-Launcher @('--last-consumer','pass') 'linked' 'linked-job' $z) fail 'Retained or unresolved boundaries'
$detail=Get-ChildItem -LiteralPath $l -Filter 'linked.exceptions.*.json'
$held=Read-SlotRecord $detail.FullName
if ((Get-Content "$external/sentinel" -Raw).Trim() -cne 'external' -or
    (Test-Path "$l/linked.finished.json") -or (Test-Path "$linkedBase/build/owned/generated.bin") -or
    $held.exceptions.Count -ne 1 -or $held.exceptions[0].relative -cne 'build/excluded' -or
    $held.exceptions[0].kind -cne 'retained-boundary') { throw 'Excluded link was followed, the private duplicate remained, or the reservation released' }
$dup=Scope 'linked-dup' 'linked-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=linked-dup','--phase=empty') '' 'linked-job' $dup) fail 'Resolve the previous slot'
'PASS excluded linked sibling preserved, owned file cleaned, reservation remained held'


# Fresh data-only fake launcher for the cap, independent of the lifecycle cases above.
$prior=$f
$f=Join-Path (Split-Path -Parent $prior) ("validation-capacity-synthetic-"+[guid]::NewGuid().ToString('N'))
if(Test-Path -LiteralPath $f){throw 'Fresh fixture already exists'}
$l=Join-Path $f '.data/tmp/validation-lifecycle'
foreach($folder in "$f/tools/windows",$l){[void][IO.Directory]::CreateDirectory($folder)}
foreach($item in 'fake-xmake.ps1','tools/xmake.ps1','tools/workspace.ps1','tools/windows/validation-lifecycle.ps1','tools/windows/archives.ps1','tools/windows/toolchain.ps1'){
    Copy-Item -LiteralPath (Join-Path $prior $item) -Destination (Join-Path $f $item)
}
$stub=Join-Path $f 'fake-xmake.ps1'
$s=[IO.File]::ReadAllText($stub)
$anchor='if($args[-1] -in ''setup'',''fail''){exit 7}'
$s=$s.Replace($anchor,'if($env:WRECKSHOP_VALIDATION_SLOT -eq ''failedcap'' -and $args[-1] -eq ''fail''){ Set-Content -LiteralPath "$base/build/unowned.bin" ''leave this unchanged'' }'+[char]10+$anchor)
[IO.File]::WriteAllText($stub,$s)
$fixturePayload += Register-FixturePayload $f
foreach($relative in '.data/tmp/bf0/.data/build/debug','.data/tmp/validation-legacy/build/debug'){
    $legacy=Join-Path $f $relative
    [void][IO.Directory]::CreateDirectory($legacy)
    Set-Content -LiteralPath "$legacy/wreckshop.exe" 'retained synthetic engine marker'
}
Write-SlotRecord "$l/engine-output-roots.json" @{roots=@('.data/tmp/validation-legacy/build','.data/tmp/bf0/.data/build')}
$initial=@(Get-EngineBuildInventory $f $l @())
if($initial.Count -ne 3 -or @($initial | Where-Object state -CEQ retained).Count -ne 2){throw 'Legacy or primary count differs'}
$scopes=@{}
$race=@{}
foreach($label in 'final-a','final-b'){
    $scopes[$label]=Scope $label "$label-job" 'cache-only'
    $race[$label]=Start-Launcher @("--init-slot=$label",'--phase=cache-only') '' "$label-job" $scopes[$label]
}
$winner=$null
$blocked=0
foreach($label in 'final-a','final-b'){
    $child=$race[$label]
    try{
        if(!$child.p.WaitForExit(15000)){ $child.p.Kill($true); throw 'Concurrent allocation cap timed out' }
        $out=$child.o.GetAwaiter().GetResult()+$child.e.GetAwaiter().GetResult()
        if($child.p.ExitCode -eq 0){
            if($winner){throw 'Two last-position requests succeeded'}
            $winner=$label
        } elseif($out -match 'Engine build capacity held \(4/4\)') { $blocked++ }
        else {throw "Wrong allocation error: $out"}
    } finally { $child.p.Dispose() }
}
if(!$winner -or $blocked -ne 1){throw 'Exactly one allocation must win'}
End-Launcher (Start-Launcher @('early') $winner "$winner-job" $scopes[$winner]) pass
$full=@(Get-EngineBuildInventory $f $l @(Read-SlotTickets $l))
if($full.Count -ne 4 -or @($full | Where-Object root -EQ ".data/tmp/validation-$winner/build").Count -ne 1){
    throw 'Ticket and populated directory were double counted'
}
End-Launcher (Start-Launcher @("--recover-slot=$winner","--scope-sha256=$($scopes[$winner])") '' '' '') pass
if(@(Get-EngineBuildInventory $f $l @(Read-SlotTickets $l)).Count -ne 3){throw 'Recovery did not release exact position'}
'PASS primary + legacy union, atomic final position, populated-ticket dedup and recovery at capacity'
$failed=Scope 'failedcap' 'failed-cap-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=failedcap','--phase=empty') '' 'failed-cap-job' $failed) pass
End-Launcher (Start-Launcher @('fail') 'failedcap' 'failed-cap-job' $failed) fail 'code 7'
$failure=Read-SlotRecord "$l/failedcap-terminal.json"
if($failure.exit -ne 7 -or (Test-Path "$l/failedcap.finished.json") -or
   !(Test-Path "$f/.data/tmp/validation-failedcap/build/unowned.bin")){
    throw 'Failed retained job did not hold capacity'
}
$next=Scope 'fifth' 'fresh-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=fifth','--phase=empty') '' 'fresh-job' $next) fail 'Engine build capacity held \(4/4\)'
'PASS failed job with retained unowned output held the fourth position'
Complete-FixturePayload
