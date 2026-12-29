param([hashtable] $Inputs)

$json = Get-SimulatorOutput $Inputs.State 'self-test'
$original = Read-SimulatorReport $json 'self-test'
Assert-SimulatorWitness $original $Inputs.State.Oracle 'seeded'
Assert-SimulatorRefusal { Read-SimulatorReport ($json.TrimEnd([char]10, [char]13)) 'self-test' } 'Simulator self-test output is missing the final newline.'
'reject-missing-newline'
