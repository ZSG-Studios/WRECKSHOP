#Requires -Version 7.2
# CORE-00: starts and exits the guest-free experience as a separate process.
# Each case edits one thing in a disposable package folder. Expected text is written
# here and in experiences/blank/tests/expected, never read from the program.
param(
    # The program, then any arguments that come before the case's own.
    [Parameter(Mandatory)] [string[]] $Program,
    # What it links, one 'name version' per line, as `cargo tree --prefix none` prints it.
    [Parameter(Mandatory)] [string[]] $Dependencies,
    # A new folder for the package copies.
    [Parameter(Mandatory)] [string] $Work
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'The leftover process check needs a Linux method before this can run there.' }

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/discovery.ps1"
Add-Type -Path "$PSScriptRoot/ProcessTree.cs"
$inventory = Get-Inventory
if (Test-Path -LiteralPath $Work) { throw "Work folder already exists: $Work" }
$Work = [IO.Directory]::CreateDirectory($Work).FullName

# A hang guard, not a performance limit.
$timeoutSeconds = 60
$sizeLimit = 65536
# Crates that run Wasm or scripts, with their families such as wasmtime-environ. Only the
# worker may link one.
$guestRuntimes = 'wreckshop-worker', 'wasmtime', 'wasmi', 'wasmer', 'wasm3', 'wasmedge', 'wamr',
    'v8', 'deno_core', 'boa_engine', 'rquickjs', 'mlua', 'rhai', 'pyo3'
$expectedStartup = @(Get-Content -LiteralPath "$root/experiences/blank/tests/expected/startup.txt")

function New-Packages([string] $Case) {
    $copy = "$Work/$Case"
    [void][IO.Directory]::CreateDirectory($copy)
    foreach ($folder in 'experiences', 'addons') {
        Copy-Item -LiteralPath "$root/$folder" -Destination "$copy/$folder" -Recurse
    }
    if (Test-Path -LiteralPath "$copy/experiences/sandbox") { throw 'Sandbox files are present.' }
    return $copy
}

function Edit-Package([string] $Path, [string] $Old, [string] $New) {
    $text = [IO.File]::ReadAllText($Path)
    if (!$text.Contains($Old)) { throw "Fixture edit found nothing in ${Path}: $Old" }
    [IO.File]::WriteAllText($Path, $text.Replace($Old, $New))
}

function Set-FileSize([string] $Path, [int] $Bytes) {
    $text = [IO.File]::ReadAllText($Path) + '#'
    [IO.File]::WriteAllText($Path, $text.PadRight($Bytes, 'x'))
    if ((Get-Item -LiteralPath $Path).Length -ne $Bytes) { throw "Fixture is not $Bytes bytes: $Path" }
}

# Direct children by parent ID. This also finds one that left the job, as programs started
# by a packaged app do. The time range excludes a reused process ID.
function Get-Children([int] $Id, [DateTime] $From, [DateTime] $To) {
    @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $Id" |
        Where-Object { $_.CreationDate -ge $From.AddSeconds(-1) -and $_.CreationDate -le $To.AddSeconds(1) })
}

# Null while another process still holds the file.
function Read-Released([string] $Path) {
    try { $stream = [IO.File]::Open($Path, 'Open', 'Read', 'None') } catch [IO.IOException] { return $null }
    try { return [IO.StreamReader]::new($stream).ReadToEnd().Replace("`r`n", "`n") } finally { $stream.Dispose() }
}

$launches = 0
function Invoke-Program([string[]] $Command, [string] $Directory = $root) {
    $script:launches++
    $files = "$Work/launch-$launches"
    $from = [DateTime]::Now
    $tree = [ProcessTree]::new($Command, $Directory, "$files.out", "$files.err")
    try {
        if (!$tree.Wait($timeoutSeconds * 1000)) { throw "no exit within $timeoutSeconds seconds" }
        $to = [DateTime]::Now
        # Windows may need a moment to finish closing the program.
        $deadline = [DateTime]::UtcNow.AddSeconds(5)
        while ($true) {
            $children = @(Get-Children $tree.Id $from $to)
            $running = @(@($tree.Running) + @($children.ProcessId) | Where-Object { $_ } | Sort-Object -Unique)
            $output = Read-Released "$files.out"
            $errors = Read-Released "$files.err"
            if (!$running -and $null -ne $output -and $null -ne $errors) { break }
            if ([DateTime]::UtcNow -ge $deadline) { break }
            Start-Sleep -Milliseconds 200
        }
        $names = @($running | ForEach-Object { (Get-Process -Id $_ -ErrorAction SilentlyContinue).ProcessName } | Sort-Object)
        foreach ($child in $children) { Stop-Process -Id $child.ProcessId -ErrorAction SilentlyContinue }
        return [pscustomobject]@{
            ExitCode = $tree.ExitCode
            Started = $tree.Started
            Remaining = $names
            Held = $null -eq $output -or $null -eq $errors
            Output = "$output"
            Error = "$errors".Trim()
        }
    } finally {
        # Nothing the program started may outlive its case.
        $tree.Stop()
        $tree.Dispose()
    }
}

# Windows PowerShell, for the controls. PowerShell 7 may be a packaged app, whose children leave
# the job. Nothing here may open a window.
$shell = "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe"
function Get-HiddenStart([string] $Script) {
    $arguments = '-NoProfile -NonInteractive -Command ' + $Script.Replace("'", "''")
    return "`$s = [Diagnostics.ProcessStartInfo]::new('$shell', '$arguments'); " +
        '$s.UseShellExecute = $false; $s.CreateNoWindow = $true; $p = [Diagnostics.Process]::Start($s)'
}

function Invoke-Wreckshop([string[]] $Arguments, [string] $Directory = $root) {
    return Invoke-Program (@($Program) + $Arguments) $Directory
}

# The next functions return every problem found. No output means the result is right.
function Test-Exit($Result, [int] $Code) {
    if ($Result.ExitCode -ne $Code) { "exit $($Result.ExitCode), expected $Code. $($Result.Error)" }
    # A console program without a window gets one console host from Windows.
    if ($Result.Started -ne 2) { "$($Result.Started) processes ran, expected the program and its console host" }
    if ($Result.Remaining) { "$($Result.Remaining.Count) processes remain: $($Result.Remaining -join ', ')" }
    if ($Result.Held) { 'output held open after exit' }
}

# Exact, including blank lines and the final line break.
function Test-Output([string] $Actual, [string[]] $Expected, [string] $Name) {
    if ($Actual -cne (($Expected -join "`n") + "`n")) { "$Name differs: $($Actual.Replace("`n", ' | '))" }
}

function Test-Startup($Result, [string] $Requested, [string[]] $Expected) {
    Test-Exit $Result 0
    if ($Result.Error) { "unexpected stderr: $($Result.Error)" }
    $loaded = @($Result.Output -split "`n" | Where-Object { $_ -clike 'loaded *' } | ForEach-Object { $_.Substring(7) }) -join ', '
    if ($loaded -cne $Requested) { "loaded $loaded, requested $Requested" }
    Test-Output $Result.Output $Expected 'startup output'
}

function Test-Dependencies([string[]] $Lines) {
    if (!($Lines -cmatch '^wreckshop v')) { return 'dependencies do not list wreckshop' }
    foreach ($line in $Lines -cmatch "^(?:$($guestRuntimes -join '|'))(?:[-_][\w-]*)? v\d" | Sort-Object -Unique) {
        "guest runtime linked: $($line.Split(' ')[0])"
    }
}

function Assert-None([object[]] $Problems) {
    $found = @($Problems | Where-Object { $_ })
    if ($found) { throw ($found -join "`n") }
}

# For the controls: exactly these problems, in this order.
function Assert-Caught([string[]] $Problems, [string[]] $Expected) {
    if (($Problems -join "`n") -cne ($Expected -join "`n")) { throw "Not caught as expected: $($Problems -join "`n")" }
}

function Assert-Blank([string] $Packages) {
    $result = Invoke-Wreckshop '--startup', $Packages, 'blank'
    Assert-None (Test-Startup $result 'blank' $expectedStartup)
}

function Assert-Catalog([string[]] $Arguments, [string[]] $Expected, [string] $Directory = $root) {
    $result = Invoke-Wreckshop (@('--catalog') + $Arguments) $Directory
    if ($result.Error) { throw "unexpected stderr: $($result.Error)" }
    Assert-None (@(Test-Exit $result 0) + @(Test-Output $result.Output $Expected 'catalog'))
}

# A refusal exits 1, names the bad input and prints nothing, so no session started.
function Assert-Refused([string[]] $Arguments, [string[]] $Reasons, [string] $Directory = $root) {
    $result = Invoke-Wreckshop $Arguments $Directory
    $problems = @(Test-Exit $result 1)
    if ($result.Output) { $problems += "printed: $($result.Output.Replace("`n", ' | '))" }
    foreach ($reason in $Reasons) {
        if (!$result.Error.Contains($reason)) { $problems += "stderr lacks '$reason': $($result.Error)" }
    }
    Assert-None $problems
}

function Assert-PackageRefused([string] $Packages, [string[]] $Reasons, [string] $Id = 'blank') {
    Assert-Refused '--startup', $Packages, $Id $Reasons
}

function Set-Mode([string] $Packages, [string] $Mode) {
    foreach ($file in 'experience.toml', 'shared/profile.toml') {
        Edit-Package "$Packages/experiences/blank/$file" 'game_mode = "none"' "game_mode = `"$Mode`""
    }
}

function Set-Addons([string] $Packages, [string[]] $Files, [string] $Id) {
    foreach ($file in $Files) {
        Edit-Package "$Packages/experiences/blank/$file" 'addons = []' "addons = [`"$Id`"]"
    }
}

function Add-Experience([string] $Packages, [string] $Folder, [string] $Id) {
    Copy-Item -LiteralPath "$Packages/experiences/blank" -Destination "$Packages/experiences/$Folder" -Recurse
    Edit-Package "$Packages/experiences/$Folder/experience.toml" 'id = "blank"' "id = `"$Id`""
}

$cases = [ordered]@{
    'blank' = { param($name) Assert-Blank (New-Packages $name) }
    'catalog-list' = { Assert-Catalog @() $inventory.Catalog }
    'catalog-movement' = {
        Assert-Catalog 'movement' 'experience movement 0.1.0 | mode movement | client and server: movement-rust' }
    'catalog-elsewhere' = {
        # The workspace owns TEMP and all output; only the child working directory is external.
        $elsewhere = [Environment]::SystemDirectory
        $relative = [IO.Path]::GetRelativePath($root, $elsewhere)
        if (!([IO.Path]::IsPathFullyQualified($relative) -or $relative -eq '..' -or $relative.StartsWith('..\'))) {
            throw 'The catalog working directory is inside the repository.'
        }
        for ($item = [IO.DirectoryInfo]::new($elsewhere); $item; $item = $item.Parent) {
            if (!$item.Exists -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "The catalog working directory is missing or linked: $($item.FullName)"
            }
        }
        Assert-Catalog @() $inventory.Catalog $elsewhere }
    'catalog-blank' = { Assert-Catalog 'blank' 'experience blank 0.1.0 | mode none | client and server: none' }
    'no-guest-runtime' = { Assert-None (Test-Dependencies $Dependencies) }
    'manifest-at-limit' = { param($name)
        $packages = New-Packages $name
        Set-FileSize "$packages/experiences/blank/experience.toml" $sizeLimit
        Assert-Blank $packages }

    'unknown-experience' = { param($name)
        Assert-PackageRefused (New-Packages $name) 'unknown experience absent' 'absent' }
    'unknown-mode' = { param($name)
        $packages = New-Packages $name
        Set-Mode $packages 'arcade'
        Assert-PackageRefused $packages 'experience blank: unknown game mode arcade' }
    'empty-mode' = { param($name)
        $packages = New-Packages $name
        Set-Mode $packages ''
        Assert-PackageRefused $packages 'experience blank: empty game mode' }
    'missing-mode' = { param($name)
        $packages = New-Packages $name
        Edit-Package "$packages/experiences/blank/experience.toml" 'game_mode = "none"' ''
        Assert-PackageRefused $packages 'experiences/blank/experience.toml', 'missing field `game_mode`' }
    'mode-mismatch' = { param($name)
        $packages = New-Packages $name
        Edit-Package "$packages/experiences/blank/shared/profile.toml" '"none"' '"movement"'
        Assert-PackageRefused $packages 'experience blank: game mode none differs from shared profile movement' }
    'absent-addon' = { param($name)
        $packages = New-Packages $name
        Set-Addons $packages 'experience.toml', 'client/profile.toml', 'server/profile.toml' 'absent-rust'
        Assert-PackageRefused $packages 'experience blank: missing addon absent-rust' }
    'undeclared-addon' = { param($name)
        $packages = New-Packages $name
        Set-Addons $packages 'client/profile.toml' 'movement-rust'
        Assert-PackageRefused $packages 'experience blank: client selects undeclared addon movement-rust' }
    'unused-addon' = { param($name)
        $packages = New-Packages $name
        Set-Addons $packages 'experience.toml' 'movement-rust'
        Assert-PackageRefused $packages 'experience blank: addon movement-rust is in neither realm' }
    'wrong-realm' = { param($name)
        $packages = New-Packages $name
        Edit-Package "$packages/experiences/blank/client/profile.toml" '"client"' '"server"'
        Assert-PackageRefused $packages 'experiences/blank/client/profile.toml: realm server' }
    'missing-profile' = { param($name)
        $packages = New-Packages $name
        [IO.File]::Delete("$packages/experiences/blank/server/profile.toml")
        Assert-PackageRefused $packages 'missing file experiences/blank/server/profile.toml' }
    'reserved-id' = { param($name)
        $packages = New-Packages $name
        Add-Experience $packages 'reserved' 'none'
        Assert-PackageRefused $packages 'experiences/reserved: ID none is reserved' }
    'duplicate-id' = { param($name)
        $packages = New-Packages $name
        Add-Experience $packages 'second' 'blank'
        Assert-PackageRefused $packages 'duplicate package ID blank' }
    'guest-required' = { param($name)
        Assert-PackageRefused (New-Packages $name) 'experience movement needs addon movement-rust, and --startup is guest-free' 'movement' }
    'missing-argument' = { Assert-Refused '--startup', $root 'usage: wreckshop' }
    'unknown-argument' = { Assert-Refused '--startpu', $root, 'blank' 'usage: wreckshop' }
    'catalog-unknown' = { Assert-Refused '--catalog', 'movement-unknown' 'unknown builtin: movement-unknown' }
    'catalog-blank-elsewhere' = { param($name)
        # `blank` comes from the current folder. The embedded packages must not replace it.
        $empty = [IO.Directory]::CreateDirectory("$Work/$name").FullName
        Assert-Refused '--catalog', 'blank' 'missing folder experiences' $empty }
    'manifest-oversized' = { param($name)
        $packages = New-Packages $name
        Set-FileSize "$packages/experiences/blank/experience.toml" ($sizeLimit + 1)
        Assert-PackageRefused $packages 'experiences/blank/experience.toml', 'exceeds size limit' }
    'linked-package' = { param($name)
        $packages = New-Packages $name
        $link = "$packages/experiences/blank"
        $target = "$Work/$name-target"
        Move-Item -LiteralPath $link -Destination $target
        [void](New-Item -ItemType Junction -Path $link -Target $target)
        try { Assert-PackageRefused $packages 'experiences/blank is a link' }
        # Not recursive, so this can only remove the junction itself.
        finally { [IO.Directory]::Delete($link) }
        if (!(Test-Path -LiteralPath "$target/experience.toml")) { throw 'The junction target was changed.' } }

    # The controls prove that the checks above can fail.
    'fallback-movement' = { param($name)
        # Launch movement where blank was requested, as a substituting loader would.
        $packages = New-Packages $name
        $movement = "$packages/experiences/movement"
        foreach ($file in 'experience.toml', 'shared/profile.toml') {
            Edit-Package "$movement/$file" 'game_mode = "movement"' 'game_mode = "none"'
        }
        foreach ($file in 'experience.toml', 'client/profile.toml', 'server/profile.toml') {
            Edit-Package "$movement/$file" 'addons = ["movement-rust"]' 'addons = []'
        }
        $result = Invoke-Wreckshop '--startup', $packages, 'movement'
        Assert-None (Test-Startup $result 'movement' (@('loaded movement') + $expectedStartup[1..($expectedStartup.Count - 1)]))
        $problems = @(Test-Startup $result 'blank' $expectedStartup)
        if ($problems[0] -cne 'loaded movement, requested blank') { throw "Not caught: $($problems -join "`n")" } }
    'leftover-process' = {
        $result = Invoke-Program $shell, '-NoProfile', '-NonInteractive', '-Command', (Get-HiddenStart 'Start-Sleep 60')
        Assert-Caught (Test-Exit $result 0) '4 processes ran, expected the program and its console host',
            '2 processes remain: conhost, powershell', 'output held open after exit' }
    'leftover-grandchild' = {
        # The process between has finished. It still counts, and no parent ID leads to the
        # one that remains.
        $script = (Get-HiddenStart (Get-HiddenStart 'Start-Sleep 60')) + '; $p.WaitForExit()'
        $result = Invoke-Program $shell, '-NoProfile', '-NonInteractive', '-Command', $script
        Assert-Caught (Test-Exit $result 0) '6 processes ran, expected the program and its console host',
            '2 processes remain: conhost, powershell', 'output held open after exit' }
    'guest-runtime' = {
        $program = 'wreckshop v0.1.0 (game)', 'bevy v0.1.0', 'wasm-bindgen v0.2.0'
        Assert-None (Test-Dependencies $program)
        foreach ($crate in $guestRuntimes + 'wasmtime-environ', 'wasmi_core', 'wamr-rust-sdk') {
            Assert-Caught (Test-Dependencies ($program + "$crate v1.0.0")) "guest runtime linked: $crate"
        }
        Assert-Caught (Test-Dependencies 'bevy v0.1.0') 'dependencies do not list wreckshop' }
    'catalog-changed' = {
        $output = (Invoke-Wreckshop '--catalog').Output
        Assert-None (Test-Output $output $inventory.Catalog 'catalog')
        $changed = $output.Substring($output.IndexOf("`n") + 1)
        Assert-Caught (Test-Output $changed $inventory.Catalog 'catalog') "catalog differs: $($changed.Replace("`n", ' | '))" }
}
foreach ($language in $inventory.Languages) {
    $cases["catalog-movement-$language"] = { param($name)
        $id = $name.Substring('catalog-movement-'.Length)
        Assert-Catalog "movement-$id" "addon movement-$id 0.1.0 | client and server: addons/$id/movement/shared/src" }
}

$executed = @()
$failed = @()
foreach ($name in $cases.Keys) {
    try {
        & $cases[$name] $name
        Write-Output "PASS $name"
    } catch {
        $failed += $name
        Write-Output "FAIL $name"
        Write-Output $_.Exception.Message
    }
    $executed += $name
}

$suite = $inventory.Suites | Where-Object Id -ceq 'startup'
$expected = @($suite.Pass) + @($suite.Refused) + @($suite.Control)
$problems = @(Compare-Cases $expected $executed)
if ($failed -or $problems) { throw "Startup checks failed: $(@($failed) + $problems -join ', ')" }
Write-Output "Startup verified: $($executed.Count) of $($expected.Count) cases."
