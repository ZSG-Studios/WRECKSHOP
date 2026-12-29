param([hashtable] $Inputs)

$report = Read-SimulatorReport (Get-SimulatorOutput $Inputs.State 'self-test') 'self-test'
Assert-SimulatorWitness $report $Inputs.State.Oracle 'baseline'
'baseline-witness'
