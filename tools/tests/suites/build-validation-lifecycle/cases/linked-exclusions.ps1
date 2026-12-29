. "$PSScriptRoot/../fixture.ps1"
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
foreach ($sibling in 'a-first','z-last') {
    [void][IO.Directory]::CreateDirectory("$linkedBase/build/excluded/$sibling")
    Set-Content -LiteralPath "$linkedBase/build/excluded/$sibling/file" 'ordinary'
}
$linkedProbe = Get-EngineBuildLocation $f '.data/tmp/validation-linked/build/excluded'
if ($linkedProbe.state -cne 'unresolved' -or $linkedProbe.reason -cne 'linked item external') {
    throw 'Inventory followed or missed a linked directory'
}
End-Launcher (Start-Launcher @('--last-consumer','pass') 'linked' 'linked-job' $z) fail 'Retained or unresolved boundaries'
$detail=Get-ChildItem -LiteralPath $l -Filter 'linked.exceptions.*.json'
$held=Read-SlotRecord $detail.FullName
if ((Get-Content -LiteralPath "$external/sentinel" -Raw).Trim() -cne 'external' -or
    (Test-Path -LiteralPath "$l/linked.finished.json") -or (Test-Path -LiteralPath "$linkedBase/build/owned/generated.bin") -or
    $held.exceptions.Count -ne 1 -or $held.exceptions[0].relative -cne 'build/excluded' -or
    $held.exceptions[0].kind -cne 'retained-boundary') { throw 'Excluded link was followed, the private duplicate remained, or the reservation released' }
$dup=Scope 'linked-dup' 'linked-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=linked-dup','--phase=empty') '' 'linked-job' $dup) fail 'Resolve the previous slot'
'PASS excluded linked sibling preserved, owned file cleaned, reservation remained held'
