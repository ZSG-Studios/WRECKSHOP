#Requires -Version 7.2
# CORE-00: starts and exits the guest-free experience as a separate process.
# Each case edits one thing in a disposable package folder. Expected text is written
# here and in experiences/blank/tests/expected, never read from the program.
param(
    # The program, then any arguments that come before the case's own.
    [Parameter(Mandatory)] [string[]] $Program,
    # A new folder for the package copies.
    [Parameter(Mandatory)] [string] $Work
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'The leftover process check needs a Linux method before this can run there.' }

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/discovery.ps1"
$inventory = Get-Inventory
if (Test-Path -LiteralPath $Work) { throw "Work folder already exists: $Work" }
$Work = [IO.Directory]::CreateDirectory($Work).FullName

# A hang guard, not a performance limit.
$timeoutSeconds = 60
$sizeLimit = 65536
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

# Processes started by the given one. The time range excludes a reused process ID.
function Get-Children([int] $Id, [DateTime] $From, [DateTime] $To) {
    @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $Id" |
        Where-Object { $_.CreationDate -ge $From.AddSeconds(-1) -and $_.CreationDate -le $To.AddSeconds(1) })
}

function Invoke-Program([string[]] $Command, [string] $Directory = $root) {
    $start = [Diagnostics.ProcessStartInfo]::new($Command[0])
    foreach ($argument in $Command | Select-Object -Skip 1) { $start.ArgumentList.Add($argument) }
    $start.WorkingDirectory = $Directory
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        $from = $process.StartTime
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit($timeoutSeconds * 1000)) {
            $process.Kill($true)
            throw "no exit within $timeoutSeconds seconds"
        }
        # The console host of a windowless process may close just after it.
        $deadline = [DateTime]::UtcNow.AddSeconds(5)
        do {
            $children = @(Get-Children $process.Id $from $process.ExitTime)
            if (!$children) { break }
            Start-Sleep -Milliseconds 200
        } while ([DateTime]::UtcNow -lt $deadline)
        $complete = [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($stdout, $stderr), 5000)
        return [pscustomobject]@{
            ExitCode = $process.ExitCode
            Lines = if ($complete) { @($stdout.Result -split '\r?\n' | Where-Object { $_ }) } else { @() }
            Error = if ($complete) { $stderr.Result.Trim() } else { 'output held open after exit' }
            Children = $children
        }
    } finally { $process.Dispose() }
}

function Invoke-Wreckshop([string[]] $Arguments, [string] $Directory = $root) {
    return Invoke-Program (@($Program) + $Arguments) $Directory
}

# The next functions return every problem found. No output means the result is right.
function Test-Exit($Result, [int] $Code) {
    if ($Result.ExitCode -ne $Code) { "exit $($Result.ExitCode), expected $Code. $($Result.Error)" }
    if ($Result.Children) { "$($Result.Children.Count) process remains: $($Result.Children.Name -join ', ')" }
}

function Test-Lines([string[]] $Actual, [string[]] $Expected, [string] $Name) {
    if (($Actual -join "`n") -cne ($Expected -join "`n")) { "$Name differs: $($Actual -join ' | ')" }
}

function Test-Startup($Result, [string] $Requested, [string[]] $Expected) {
    Test-Exit $Result 0
    if ($Result.Error) { "unexpected stderr: $($Result.Error)" }
    $loaded = @($Result.Lines | Where-Object { $_ -clike 'loaded *' } | ForEach-Object { $_.Substring(7) }) -join ', '
    if ($loaded -cne $Requested) { "loaded $loaded, requested $Requested" }
    Test-Lines $Result.Lines $Expected 'startup output'
}

function Assert-None([object[]] $Problems) {
    $found = @($Problems | Where-Object { $_ })
    if ($found) { throw ($found -join "`n") }
}

function Assert-Blank([string] $Packages) {
    $result = Invoke-Wreckshop '--startup', $Packages, 'blank'
    Assert-None (Test-Startup $result 'blank' $expectedStartup)
}

function Assert-Catalog([string[]] $Arguments, [string[]] $Expected, [string] $Directory = $root) {
    $result = Invoke-Wreckshop (@('--catalog') + $Arguments) $Directory
    Assert-None (@(Test-Exit $result 0) + @(Test-Lines $result.Lines $Expected 'catalog'))
}

# A refusal exits 1, names the bad input and prints nothing, so no session started.
function Assert-Refused([string[]] $Arguments, [string[]] $Reasons) {
    $result = Invoke-Wreckshop $Arguments
    $problems = @(Test-Exit $result 1)
    if ($result.Lines) { $problems += "printed: $($result.Lines -join ' | ')" }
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
        $elsewhere = [IO.Path]::GetTempPath()
        if (!([IO.Path]::GetRelativePath($root, $elsewhere) -match '^\.\.|^[A-Za-z]:')) {
            throw 'The temporary folder is inside the repository.'
        }
        Assert-Catalog @() $inventory.Catalog $elsewhere }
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
        Assert-PackageRefused (New-Packages $name) 'experience movement needs addon movement-rust' 'movement' }
    'missing-argument' = { Assert-Refused '--startup', $root 'usage: wreckshop' }
    'unknown-argument' = { Assert-Refused '--startpu', $root, 'blank' 'usage: wreckshop' }
    'catalog-unknown' = { Assert-Refused '--catalog', 'movement-unknown' 'unknown builtin: movement-unknown' }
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
        try { Assert-PackageRefused $packages 'experiences/blank', 'link' }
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
        Assert-None (Test-Startup $result 'movement' (@('loaded movement') + $expectedStartup[1..6]))
        $problems = @(Test-Startup $result 'blank' $expectedStartup)
        if ($problems[0] -cne 'loaded movement, requested blank') { throw "Not caught: $($problems -join "`n")" } }
    'leftover-process' = {
        $child = 'Start-Process pwsh -WindowStyle Hidden -ArgumentList "-NoProfile","-Command","Start-Sleep 120"'
        $result = Invoke-Program 'pwsh', '-NoProfile', '-Command', $child
        try {
            $problems = @(Test-Exit $result 0)
            if ($problems.Count -ne 1 -or $problems[0] -cnotlike '1 process remains: pwsh*') {
                throw "Not caught: $($problems -join "`n")"
            }
        } finally {
            foreach ($process in $result.Children) { Stop-Process -Id $process.ProcessId -ErrorAction SilentlyContinue }
        } }
    'catalog-changed' = {
        $lines = (Invoke-Wreckshop '--catalog').Lines
        Assert-None (Test-Lines $lines $inventory.Catalog 'catalog')
        if (!(Test-Lines $lines[1..($lines.Count - 1)] $inventory.Catalog 'catalog')) { throw 'Not caught.' } }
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
