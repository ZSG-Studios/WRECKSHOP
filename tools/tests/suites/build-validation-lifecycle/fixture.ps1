# Keep both tracked launcher payloads and their original cleanup checks per case.
param([switch] $Capacity)

$f=Join-Path $fixtureTmp ("validation-lifecycle-synthetic-"+[guid]::NewGuid().ToString('N'))
if(Test-Path -LiteralPath $f){throw 'Fresh fixture already exists'}
$lt=Join-Path $f 'tools/windows'
$l=Join-Path $f '.data/tmp/validation-lifecycle'
[void][IO.Directory]::CreateDirectory($lt)
[void][IO.Directory]::CreateDirectory($l)
Copy-Item -LiteralPath "$toolsRoot/xmake.ps1" -Destination "$f/tools/xmake.ps1"
Copy-Item -LiteralPath "$toolsRoot/windows/validation-lifecycle.ps1" -Destination "$lt/validation-lifecycle.ps1"
@'
$env:PSModulePath="$PSHOME/Modules"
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

# The capacity variant simulates a failure that leaves an unowned build input.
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
if (!$Capacity) {
    $f = $prior
    $l = Join-Path $f '.data/tmp/validation-lifecycle'
}
. "$f/tools/windows/validation-lifecycle.ps1"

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
