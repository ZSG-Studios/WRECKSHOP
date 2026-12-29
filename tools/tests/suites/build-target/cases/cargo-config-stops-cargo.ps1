param($copy)
Edit-Tooling "$copy/tree" 'tools/cargo.ps1' 'throw' 'throw'
Add-File "$copy/.cargo/config.toml" '[env]'
# Starting a stand-in would fail with another message.
[void](Add-Toolchain $copy)
$output = pwsh -NoProfile -Command "try { & '$copy/tree/tools/cargo.ps1' tree } catch { [Console]::WriteLine(`$_.Exception.Message) }"
$planted = [IO.Path]::GetFullPath("$copy/.cargo/config.toml")
if (!"$output".StartsWith('Cargo would read settings from outside this checkout: ') -or !"$output".Contains($planted)) { throw "$output" }
