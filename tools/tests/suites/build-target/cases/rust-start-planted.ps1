param($copy)
$lines = '& "$rust/bin/cargo.exe" build', '$tool = "$rust/bin/rustc.exe"', 'cargo build', '& rustc --version',
    '& "$bin/cargo.exe"', '$out = cargo build', 'Invoke-InWorkspace { cargo build }', 'try { cargo build } catch { }',
    '$a; cargo build', '$a | cargo build', 'Invoke-Compiler cargo build', '& "cargo" build', 'Start-Process cargo',
    '$tool = ''cargo''', 'Invoke-Compiler $env:RUSTC', 'Join-Path $rust bin cargo.exe'
Add-File "$copy/tools/tests/planted.ps1" (@('# cargo build', '$suite.Cargo') + $lines -join "`n")
Assert-Findings (Get-RustStarts $copy 'tools/tests/planted.ps1') @($lines | ForEach-Object { "tools/tests/planted.ps1: $_" })
