#Requires -Version 7.2
# Preserve the target launcher and its worker contract. The registered suite owns dispatch.
param([switch] $Source, [string] $Work, [string] $CaseId)
$ErrorActionPreference = 'Stop'

# Keep the source check's rejected examples in its original fixture file. All
# modular case files remain subject to the full source and tool-start scans.
$targetExamples = @{
    Movement = 'movement-rust'
    Triple = 'x86_64-pc-windows-gnu'
    ResultRow = '| Target | `x86_64-pc-windows-gnu` |'
    Suffix = 'windows-gnu'
    Variable = 'CC_x86_64_pc_windows_gnu'
    Tool = 'tools/bin/dlltool.exe'
    Archive = 'cache/downloads/rust-mingw-1.0.0-x86_64-pc-windows-gnullvm.tar.xz'
    Install = 'tools/rust/1.0.0-x86_64-pc-windows-gnu'
    CompilerArchive = 'cache/downloads/rustc-1.0.0-x86_64-pc-windows-gnu.tar.xz'
    CompilerRuntime = 'libgcc_s_seh-1.dll'
    ThreadRuntime = 'libwinpthread-1.dll'
    LinkerFinding = 'source: .cargo/config.toml:5 [target.x86_64-pc-windows-gnu]'
    PinFinding = "source: tools/windows/rust.psd1:5 Target = 'x86_64-pc-windows-gnu'"
    MissingKeptLine = 'source: kept name found 0 times, tools/windows/zig.rs: if arg == "--target=x86_64-pc-windows-gnu" {'
    InstallFindings = @(
        'install: tools/rust/1.0.0-x86_64-pc-windows-gnu', 'install: tools/bin/dlltool.exe',
        'install: cache/downloads/rustc-1.0.0-x86_64-pc-windows-gnu.tar.xz', 'setting: CC_x86_64_pc_windows_gnu'
    )
}
$selection = @{}
if ($PSBoundParameters.ContainsKey('CaseId')) { $selection.CaseId = $CaseId }
& "$PSScriptRoot/suites/build-target/run.ps1" -Legacy -SourceOnly:$Source -Work $Work @selection
