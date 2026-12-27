#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup','doctor','list','build','test','addons','check')]
    [string] $Command = 'list',
    [string[]] $Language,
    [switch] $Offline,
    [switch] $Rebuild
)

$ErrorActionPreference = 'Stop'
if ($Language -and $Command -notin 'list','addons','check') { throw '-Language applies to list, addons or check.' }
if ($Rebuild -and $Command -notin 'addons','check') { throw '-Rebuild applies to addons or check.' }
if ($Command -eq 'setup') {
    & "$PSScriptRoot/windows/setup.ps1" -Offline:$Offline
    return
}
. "$PSScriptRoot/workspace.ps1"
$targets = (Import-PowerShellDataFile "$PSScriptRoot/addons/catalog.psd1").Targets
if ($Language) {
    $selected = @{}
    foreach ($requested in ($Language -split ',' | ForEach-Object { $_.Trim() } | Select-Object -Unique)) {
        $match = $targets | Where-Object { $requested -in $_.Id,$_.Name,$_.Alias }
        if (!$match) { throw "Unknown language '$requested'. Run tools/wreckshop.ps1 list." }
        $selected[$match.Id] = $true
    }
    $targets = @($targets | Where-Object { $selected.ContainsKey($_.Id) })
}
if ($Command -eq 'list') {
    $targets | ForEach-Object { [pscustomobject]$_ } | Select-Object Id,Name,Tool,Profile
    return
}
if ($Command -eq 'doctor') {
    Invoke-InWorkspace {
        foreach ($name in $packages.Keys) {
            $path = Join-Path $paths[$name] $packages[$name].Probe
            if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing $name. Run setup." }
        }
        foreach ($file in 'bin/rustc.exe','bin/cargo.exe','bin/rustfmt.exe','lib/rustlib/wasm32-unknown-unknown/lib/libcore-*.rlib') {
            if (!(Test-Path -Path "$rust/$file")) { throw "Missing Rust component $file. Run setup." }
        }
        foreach ($tool in 'dlltool','zig-cc','zig-cxx','zig-ar') {
            if (!(Test-Path -LiteralPath "$data/tools/bin/$tool.exe")) { throw "Missing $tool. Run setup." }
        }
        Invoke-Compiler "$rust/bin/rustc.exe" --version
        Invoke-Compiler "$rust/bin/cargo.exe" --version
        Invoke-Compiler "$($paths.wasi)/bin/clang.exe" --version
        Write-Host 'Zig ' -NoNewline
        Invoke-Compiler "$($paths.zig)/zig.exe" version
        Invoke-Compiler "$($paths.odin)/odin.exe" version
        Invoke-Compiler "$($paths.c3)/c3c.exe" --version
        Write-Host '.NET ' -NoNewline
        Invoke-Compiler "$($paths.dotnet)/dotnet.exe" --version
        Write-Host 'Node ' -NoNewline
        Invoke-Compiler "$($paths.node)/node.exe" --version
        Write-Host 'AssemblyScript ' -NoNewline
        Invoke-Compiler "$($paths.node)/node.exe" "$($paths.asc)/bin/asc.js" --version
        Write-Host 'TypeScript ' -NoNewline
        Invoke-Compiler "$($paths.ts)/lib/tsc.exe" --version
        Write-Host "QuickJS $((Get-Content -LiteralPath "$($paths.quickjs)/VERSION" -Raw).Trim())"
        Write-Host "Luau $($packages.luau.Directory.Split('/')[1]) compiler and VM sources"
    }
    return
}

if ($Command -in 'build','test','check') {
    $cargoArgs = if ($Command -eq 'check') { 'build','-p','wreckshop-worker' } else { $Command,'--workspace' }
    $cargoArgs += '--locked'
    if ($Offline) { $cargoArgs += '--offline' }
    & "$PSScriptRoot/cargo.ps1" @cargoArgs
    if ($LASTEXITCODE) { throw "Cargo $Command failed" }
}
if ($Command -in 'addons','check') {
    if (!$IsWindows) { throw 'The addon toolchain currently targets Windows x64.' }
    . "$PSScriptRoot/addons/build.ps1"
    Invoke-InWorkspace { Build-Addons -Targets $targets -Verify:($Command -eq 'check') -Rebuild:$Rebuild }
}
