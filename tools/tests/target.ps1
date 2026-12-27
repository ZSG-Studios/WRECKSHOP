#Requires -Version 7.2
# Prove that Windows uses only the LLVM target. -Source skips what needs a finished build.
param([switch] $Source)
$ErrorActionPreference = 'Stop'
$toolsDirectory = Split-Path -Parent $PSScriptRoot
. "$toolsDirectory/workspace.ps1"
. "$toolsDirectory/windows/toolchain.ps1"
. "$toolsDirectory/windows/target.ps1"

$script:cases = 0
function Assert-Findings([string] $Case, [string[]] $Actual, [string[]] $Expected) {
    $script:cases++
    $difference = Compare-Object @($Expected | Where-Object { $_ }) @($Actual | Where-Object { $_ }) -CaseSensitive
    if ($difference) { throw "$Case`n$($difference | Out-String)" }
}

$files = @(git -C $root ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -or !$files) { throw 'Cannot list the source files.' }
Assert-Findings 'source' (Get-SourceFindings $root $files) @()

# Each reintroduced GNU use must be reported, in a copy of the tooling.
$copy = "$data/testing/tools/windows/target/$(New-RunId ([DateTime]::UtcNow) 'tools/windows/target')"
$subset = @($files | Where-Object { $_ -like 'tools/*' -or $_ -like '.cargo/*' })
function Reset-Copy {
    foreach ($file in $subset) {
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$copy/$file"))
        Copy-Item -LiteralPath "$root/$file" -Destination "$copy/$file" -Force
    }
}
function Edit-Copy([string] $File, [string] $Old, [string] $New) {
    $text = [IO.File]::ReadAllText("$copy/$File")
    if (!$text.Contains($Old)) { throw "$File lacks $Old" }
    [IO.File]::WriteAllText("$copy/$File", $text.Replace($Old, $New))
}
Reset-Copy
Assert-Findings 'unchanged copy' (Get-SourceFindings $copy $subset) @()
Edit-Copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnu'
Assert-Findings 'linker table' (Get-SourceFindings $copy $subset) 'source: .cargo/config.toml:5 [target.x86_64-pc-windows-gnu]'
Reset-Copy
Edit-Copy 'tools/windows/rust.psd1' "windows-gnullvm'" "windows-gnu'"
Assert-Findings 'pin' (Get-SourceFindings $copy $subset) "source: tools/windows/rust.psd1:5 Target = 'x86_64-pc-windows-gnu'"
Reset-Copy
Edit-Copy 'tools/workspace.ps1' ' CC_x86_64_pc_windows_gnullvm' ' CC_x86_64_pc_windows_gnu'
Assert-Findings 'variable' @(Get-SourceFindings $copy $subset | ForEach-Object { $_ -replace ':\d+ .*', '' }) 'source: tools/workspace.ps1'
Reset-Copy
Edit-Copy 'tools/windows/zig.rs' '--target=x86_64-pc-windows-gnu' '--target=x86_64-pc-windows-gnullvm'
Assert-Findings 'unused kept name' (Get-SourceFindings $copy $subset) 'source: kept name found 0 times, tools/windows/zig.rs: if arg == "--target=x86_64-pc-windows-gnu" {'

$tools = "$copy/installed"
foreach ($folder in "rust/$($pin.Version)-x86_64-pc-windows-gnu", "rust/$($pin.Version)-$($pin.Target)", 'bin') {
    [void][IO.Directory]::CreateDirectory("$tools/$folder")
}
[IO.File]::WriteAllText("$tools/bin/dlltool.exe", '')
Assert-Findings 'leftover install' (Get-InstallFindings $tools 'CC_x86_64_pc_windows_gnu', 'CC_x86_64_pc_windows_gnullvm') @(
    "install: $($pin.Version)-x86_64-pc-windows-gnu", 'install: bin/dlltool.exe', 'setting: CC_x86_64_pc_windows_gnu')
Assert-Findings 'GNU graph' (Get-GraphFindings 'winit v0.30.13', 'windows_x86_64_gnu v0.52.6') @(
    'graph: windows_x86_64_gnullvm is not resolved', 'graph: windows_x86_64_gnu')

# A recorded folder must report a changed, extra and missing file.
$folder = "$copy/record"
[void][IO.Directory]::CreateDirectory($folder)
foreach ($name in 'a.exe', 'b.dll') { [IO.File]::WriteAllText("$folder/$name", $name) }
Write-ToolRecord $folder 'pins'
Assert-Findings 'intact record' (Compare-ToolRecord $folder 'pins') @()
Assert-Findings 'other pins' (Compare-ToolRecord $folder 'other') "$folder was installed from other pins"
[IO.File]::WriteAllText("$folder/a.exe", 'swapped')
[IO.File]::WriteAllText("$folder/c.a", 'c')
Remove-Item -LiteralPath "$folder/b.dll"
Assert-Findings 'changed record' (Compare-ToolRecord $folder 'pins') @(
    "changed file $folder/a.exe", "unexpected file $folder/c.a", "missing file $folder/b.dll")
Assert-Findings 'missing toolchain' (Compare-ToolRecord "$copy/absent" 'pins') "missing folder $copy/absent"

if ($Source) { Write-Output "LLVM target source checks: $cases cases passed. Install, graph and programs were not checked."; return }

Assert-Findings 'installed files' (Get-ToolchainFindings) @()
$settings = Invoke-InWorkspace { (Get-ChildItem env:).Name }
Assert-Findings 'install' (Get-InstallFindings "$data/tools" $settings) @()
$compiler = @(& "$rust/bin/rustc.exe" -vV)
Assert-Findings 'compiler host' @($compiler -like 'host: *') "host: $($pin.Target)"
$tree = @(& "$toolsDirectory/cargo.ps1" tree --locked --offline --workspace --target $pin.Target --edges 'normal,build' --prefix none)
if ($LASTEXITCODE) { throw 'cargo tree failed.' }
Assert-Findings 'graph' (Get-GraphFindings $tree) @()
foreach ($program in 'wreckshop.exe', 'wreckshop-worker.exe') {
    Assert-Findings $program (Get-ProgramFindings "$data/build/debug/$program") @()
}
Write-Output "LLVM target: $cases cases passed."
