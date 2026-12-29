param([hashtable] $Inputs)

$json = Get-SimulatorOutput $Inputs.State 'self-test'
$original = Read-SimulatorReport $json 'self-test'
Assert-SimulatorWitness $original $Inputs.State.Oracle 'seeded'
Assert-SimulatorRefusal { Read-SimulatorReport ("[" + $json + "]" + [char]10) 'self-test' } 'Simulator self-test did not produce one JSON object.'
'reject-wrapped-report'
