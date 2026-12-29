param($copy)
Assert-RecordedCompiler
$version = @(& "$rust/bin/rustc.exe" -vV)
if ($LASTEXITCODE) { throw "Compiler version query exited with $LASTEXITCODE." }
Assert-Findings @($version | Where-Object { $_ -like 'host: *' }) "host: $($pin.Target)"
