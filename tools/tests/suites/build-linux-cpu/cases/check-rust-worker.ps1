$worker = "$roleDirectory/wreckshop-worker"
if (!(Test-Path -LiteralPath $worker -PathType Leaf)) { throw 'Build the Linux worker before checking the Rust guest.' }
$guestDir = $temporary
[void][IO.Directory]::CreateDirectory($guestDir)
$module = "$guestDir/movement-rust.wasm"
# Match the Windows direct Rust guest and use this installation's Wasm linker.
$linkerPath = "$tools/rust/lib/rustlib/$target/bin/rust-lld"
$arguments = @('--target', 'wasm32-unknown-unknown', '--crate-type', 'cdylib', '--edition', '2021',
    '-C', "linker=$linkerPath", '-C', 'opt-level=3', '-C', 'panic=abort', '-C', 'strip=symbols',
    '-C', 'link-arg=--no-entry', '-C', 'link-arg=--export-memory', '-C', 'link-arg=-z',
    '-C', 'link-arg=stack-size=4096', '-C', 'link-arg=--initial-memory=65536', '-C', 'link-arg=--max-memory=65536',
    "$root/addons/rust/movement/shared/src/bridge.rs", '-o', $module)
Invoke-LinuxCpuProcess (New-HeadlessProcess "$tools/rust/bin/rustc" $arguments) 'Linux Rust guest compilation'
$start = New-HeadlessProcess $worker @('--check-addon', 'direct', $module)
$start.RedirectStandardOutput = $true
$lines = @(Invoke-LinuxCpuProcess $start 'Linux Rust worker check' 600000)
$lines
$inventory = Import-PowerShellDataFile -LiteralPath "$root/tools/tests/expected.psd1"
$cases = @(($inventory.Suites | Where-Object Id -CEQ 'worker-abi').Cases -cmatch '^[VR]\d+$')
$expected = @("CASES $($cases -join ' ')", '16 accepted, 35 refused, 35 recovered',
    'PASS  ABI v2 movement, permissions, malformed inputs and recovery')
if ($cases.Count -ne 51 -or ($lines -join "`n") -cne ($expected -join "`n")) {
    throw 'The Linux Rust worker check did not report the frozen case inventory and counts.'
}
if ($Legacy) {
    $published = "$data/target/guests/movement-rust.wasm"
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($published))
    [IO.File]::Move($module, $published, $true)
    $module = $published
}
Get-FileHash -LiteralPath $worker, $module | Format-List Hash, Path
