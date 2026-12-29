param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../descriptors.ps1"
$leg = 'impaired'
$f = New-Case $leg
$value=Read-Case $f
$end=if($leg -ceq 'zero'){1057L}else{2057L}
if(!$value.TerminalComplete -or $value.observedFinish.FinalTick -ne $end -or $value.Baselines.B.Record.role -cne 'B'){
    throw "$leg descriptor did not preserve original published fields"
}
"PASS $leg pinned positive and independent original Host finish"
