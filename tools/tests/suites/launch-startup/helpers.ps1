. "$PSScriptRoot/process-tree.ps1"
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

function Invoke-Program([string[]] $Command, [string] $Directory = $root) {
    $caseOutput.Launches++
    $files = Join-Path $caseOutput.Directory "launch-$($caseOutput.Launches)"
    $from = [DateTime]::Now
    $tree = [ProcessTree]::new($Command, $Directory, "$files.out", "$files.err")
    Invoke-StartupTreeObservation $tree {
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
