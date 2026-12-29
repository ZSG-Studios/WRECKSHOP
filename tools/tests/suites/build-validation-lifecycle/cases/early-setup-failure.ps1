. "$PSScriptRoot/../fixture.ps1"
$early=Scope 'early-fail' 'early-fail-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=early-fail','--phase=empty') '' 'early-fail-job' $early) pass
End-Launcher (Start-Launcher @('setup') 'early-fail' 'early-fail-job' $early) fail 'code 7'
$rf=Read-SlotRecord "$l/early-fail-terminal.json"
if ($rf.outcome -cne 'failed' -or $rf.exit -ne 7 -or
    (Get-Content -LiteralPath "$l/$($rf.log)" -Raw) -notmatch 'fake consumer: setup' -or
    !(Test-Path -LiteralPath "$l/early-fail.finished.json") -or
    (Test-Path -LiteralPath "$f/.data/tmp/validation-early-fail/build/owned/generated.bin")) { throw 'Ordinary setup failure was not finalized' }
End-Launcher (Start-Launcher @('early') 'early-fail' 'early-fail-job' $early) fail 'teardown started|finished|Slot teardown'
'PASS ordinary failed setup recorded exit 7, cleaned the slot and blocked the next step'
