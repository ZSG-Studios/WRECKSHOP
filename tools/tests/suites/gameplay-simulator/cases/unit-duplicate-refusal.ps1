param([hashtable] $Inputs)

# The aggregate control uses the observed block. A focused reader-only case needs no native run.
$lines = if ($Inputs.State.Units) {
    $Inputs.State.Units.Rows
} else {
    'running 4 tests'
    foreach ($name in $Inputs.State.NativeNames) { "test $name ... ok" }
    'test result: ok. 4 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s'
}
$null = Read-SimulatorUnitCases $lines $Inputs.State.NativeNames
$duplicate = @($lines | Where-Object { $_ -cmatch '\S' })
$duplicate[2] = $duplicate[1]
try {
    $null = Read-SimulatorUnitCases $duplicate $Inputs.State.NativeNames
    throw 'Simulator unit reader accepted a repeated case.'
} catch {
    if ($_.Exception.Message -cnotlike 'Simulator unit inventory differs: *duplicate case*missing case*') { throw }
}
$Inputs.State.Receipt.units.duplicateRefused = $true
'unit-duplicate-refusal'
