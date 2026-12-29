. "$PSScriptRoot/../fixture.ps1"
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
if($r.outcome -cne 'interrupted' -or $null -ne $r.exit -or !(Test-Path -LiteralPath "$l/retry.finished.json")){throw 'Wrong interruption outcome'}
'PASS stale registration and interrupted publication recovery'
