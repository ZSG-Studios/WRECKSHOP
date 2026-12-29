param($copy)
# Asking a Rust program for its version starts it.
. "$toolsDirectory/runs.ps1"
function Assert-RecordedCompiler { throw 'toolchain refused' }
$rust = "$copy/rust"
# A real program: if the guard breaks, an empty file would raise a Windows message.
[void][IO.Directory]::CreateDirectory("$rust/bin")
Copy-Item -LiteralPath "$([Environment]::SystemDirectory)/whoami.exe" -Destination "$rust/bin/rustc.exe"
$answer = try { Get-ToolVersion "$rust/bin/rustc.exe" '--version' } catch { $_.Exception.Message }
Assert-Findings $answer 'toolchain refused'
