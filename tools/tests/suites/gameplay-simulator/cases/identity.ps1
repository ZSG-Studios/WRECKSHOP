param([hashtable] $Inputs)

$report = Read-SimulatorReport (Get-SimulatorOutput $Inputs.State 'identity') 'identity'
if ($report.Count -ne 3) { throw 'Simulator identity has unexpected fields.' }
Assert-SimulatorIdentity $report
$Inputs.State.Receipt.simulator = $report
'identity'
