. "$PSScriptRoot/../fixture.ps1"
$a=Scope 'alpha' 'alpha-job' 'empty'
$b=Scope 'bravo' 'bravo-job' 'cache-only'
End-Launcher (Start-Launcher @('--init-slot=alpha','--phase=empty') '' 'alpha-job' $a) pass
End-Launcher (Start-Launcher @('--init-slot=bravo','--phase=cache-only') '' 'bravo-job' $b) pass
$c=Scope 'same' 'alpha-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=same','--phase=empty') '' 'alpha-job' $c) fail 'Resolve the previous slot'
End-Launcher (Start-Launcher @('early') 'alpha' 'alpha-job' $a) pass
# A caller's unrelated status cannot finish an otherwise successful early step.
& {
    $LASTEXITCODE = 23
    $saved = $global:LASTEXITCODE
    try { Invoke-SlotConsumer $f 'alpha' 'alpha-job' { $global:LASTEXITCODE = 0 } }
    finally { $global:LASTEXITCODE = $saved }
}
$ab="$f/.data/tmp/validation-alpha"
if (!(Test-Path -LiteralPath "$ab/build/owned/generated.bin") -or (Test-Path -LiteralPath "$l/alpha-terminal.json")) { throw 'Early command attempted teardown' }
End-Launcher (Start-Launcher @('--last-consumer','pass') 'alpha' 'alpha-job' $a) pass
if ((Test-Path -LiteralPath "$ab/build/owned/generated.bin") -or !(Test-Path -LiteralPath "$ab/logs/retained.log")) { throw 'Bad success teardown' }
$ra=Read-SlotRecord "$l/alpha-terminal.json"
if($ra.exit -ne 0 -or $ra.outcome -cne 'passed'){throw 'Bad success receipt'}
End-Launcher (Start-Launcher @('--last-consumer','fail') 'bravo' 'bravo-job' $b) fail 'code 7'
$rb=Read-SlotRecord "$l/bravo-terminal.json"
if($rb.exit -ne 7 -or $rb.outcome -cne 'failed' -or !(Test-Path -LiteralPath "$l/bravo.finished.json") -or
    (Test-Path -LiteralPath "$f/.data/tmp/validation-bravo/build/owned/generated.bin")){throw 'Bad failure teardown'}
'PASS same job, early reuse, last success and last failure'
