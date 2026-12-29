param([hashtable] $Inputs)

$wrapped = Read-SimulatorReport (Get-SimulatorOutput $Inputs.State 'self-test') 'self-test'
Assert-SimulatorWitness $wrapped $Inputs.State.Oracle 'seeded'
$wrapped.seeded.config = ,$wrapped.seeded.config
Assert-SimulatorRefusal { Assert-SimulatorWitness $wrapped $Inputs.State.Oracle 'seeded' } 'seeded config must be one object.'
'reject-wrapped-config'
