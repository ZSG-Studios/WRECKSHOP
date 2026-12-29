. "$PSScriptRoot/../fixture.ps1" -Capacity
$failed=Scope 'failedcap' 'failed-cap-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=failedcap','--phase=empty') '' 'failed-cap-job' $failed) pass
End-Launcher (Start-Launcher @('fail') 'failedcap' 'failed-cap-job' $failed) fail 'code 7'
$failure=Read-SlotRecord "$l/failedcap-terminal.json"
if($failure.exit -ne 7 -or (Test-Path -LiteralPath "$l/failedcap.finished.json") -or
   !(Test-Path -LiteralPath "$f/.data/tmp/validation-failedcap/build/unowned.bin")){
    throw 'Failed job lost its independent reservation or evidence'
}
$next=Scope 'fifth' 'fresh-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=fifth','--phase=empty') '' 'fresh-job' $next) pass
End-Launcher (Start-Launcher @('--last-consumer','pass') 'fifth' 'fresh-job' $next) pass
$remaining=@(Read-SlotTickets $l)
if($remaining.Count -ne 1 -or $remaining[0].slot -cne 'failedcap' -or
   (Get-Content -LiteralPath "$f/.data/tmp/validation-failedcap/build/unowned.bin" -Raw).Trim() -cne 'leave this unchanged'){
    throw 'An unrelated job changed retained evidence or its reservation'
}
'PASS unrelated work proceeds while failed job data and reservation remain protected'
