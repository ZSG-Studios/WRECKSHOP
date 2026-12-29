param([hashtable] $State)

$tests = Compare-CargoTests $State.TestLines $State.Own
$State.Receipt.unitTests = $tests.Counts
$State.Receipt.skipped = $tests.Skipped
$tests.Problems
# Cargo can fail after all the tests it printed have passed.
if ($State.Receipt.exitCode) { "results: cargo test exited with code $($State.Receipt.exitCode)" }
