#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$kind='string finalTick'
$fixture=New-RP45Case $leg
$terminal=$fixture.AuthorityCapture[-3]
$terminal.finalTick=if ($leg -ceq 'zero') {1057} else {2057}
$expected='Malformed or mismatched selected Host finish'
$terminal.finalTick=[string]$terminal.finalTick
try { $status=(Invoke-RP46Joint $fixture).Status } catch { $status=$_.Exception.Message }
if ($status -cne $expected) { throw "$leg $kind expected $expected observed $status" }
"$leg $kind => $status"
