#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{}, [switch] $LegacyRows)
$ErrorActionPreference = 'Stop'
if ($null -eq $Inputs -or $Inputs.psbase.Count) { throw 'Discovery takes no external inputs.' }

$discoveryTools = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$originalEnvironment = @{}
foreach ($key in 'PSModulePath', 'GIT_CONFIG_GLOBAL', 'GIT_CONFIG_NOSYSTEM', 'WRECKSHOP_VALIDATION_SLOT') {
    $originalEnvironment[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
}
$createdFixture = $false
try {
    . "$discoveryTools/workspace.ps1"
    . "$discoveryTools/discovery.ps1"
    . "$discoveryTools/addons/build.ps1"
    . "$PSScriptRoot/../../suite-runner.ps1"
    . "$PSScriptRoot/helpers.ps1"

    # The independently frozen inventory still governs both full and focused discovery.
    $expected = @((Get-Inventory).Suites | Where-Object Id -ceq 'discovery' | ForEach-Object Cases)
    $declared = (Read-RegisteredSuite $PSScriptRoot).Cases
    $problems = @(Compare-Cases $expected @($declared.Id))
    $files = @(Get-ChildItem -LiteralPath "$PSScriptRoot/cases" -Filter '*.ps1' -File -Force)
    $problems += @(Compare-Cases $expected @($files.BaseName))
    if ($problems) { throw "Discovery registration differs: $($problems -join ', ')" }
    foreach ($entry in $declared) {
        if ($entry.File -cne [IO.Path]::Combine($PSScriptRoot, 'cases', "$($entry.Id).ps1")) {
            throw "Discovery case $($entry.Id) points to the wrong file: $($entry.File)"
        }
    }
    if ($CaseId -and $CaseId -cnotin $expected) { throw "Unknown discovery case: $CaseId" }
    $selected = @(if ($CaseId) { $CaseId } else { $expected })

    # Keep the original short disposable paths even under nested Xmake and toolchain copies.
    $discoveryCheckout = $root
    $discoveryToolPaths = $paths
    $fixtureParent = Join-Path $data 'tmp'
    Assert-ValidationDirectory $fixtureParent -AllowMissing
    [void][IO.Directory]::CreateDirectory($fixtureParent)
    Assert-ValidationDirectory $fixtureParent
    $discoveryFixture = Join-Path $fixtureParent "n0reg-$([guid]::NewGuid().ToString('N'))"
    [void](New-Item -ItemType Directory -Path $discoveryFixture -ErrorAction Stop)
    $createdFixture = $true

    # Synthetic launchers own their local .data and use only the fixture's Git settings.
    Set-Content -LiteralPath "$discoveryFixture/gitignore" -Value '' -NoNewline
    $ignore = $discoveryFixture.Replace('\', '/') + '/gitignore'
    Set-Content -LiteralPath "$discoveryFixture/gitconfig" -Value @('[core]', "excludesFile = `"$ignore`"", "attributesFile = `"$ignore`"")
    $env:GIT_CONFIG_GLOBAL = "$discoveryFixture/gitconfig"
    $env:GIT_CONFIG_NOSYSTEM = '1'
    [Environment]::SetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', [NullString]::Value, 'Process')
    $discoverySources = @(git -C $root ls-files --cached --others --exclude-standard -- Cargo.toml Cargo.lock README.md .cargo xmake.lua markdowns/plan/delivery.md game addons experiences sdk tools |
        Where-Object { Test-Path -LiteralPath "$root/$_" -PathType Leaf })
    if ($LASTEXITCODE -or !$discoverySources) { throw 'Could not enumerate the discovery fixture sources.' }

    $result = $null
    Invoke-RegisteredSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs `
        -ContinueOnFailure:$LegacyRows -LegacyRows:$LegacyRows | ForEach-Object {
        if ($LegacyRows -and $_ -is [string]) {
            # The legacy launcher counts only a verdict and ID on their own line.
            if ($_ -cmatch '(?s)\A(FAIL \S+) (.+)\z') {
                Write-Output $Matches[1]
                Write-Output $Matches[2]
            } else { Write-Output $_ }
        }
        elseif ($null -ne $result) { throw 'Discovery returned multiple suite results.' }
        else { $result = $_ }
    }
    $executed = @($result.Cases | ForEach-Object Id)
    $problems = @(Compare-Cases $selected $executed)
    if ($problems -or $result.Result -cne 'pass' -or @($result.Cases | Where-Object Result -cne 'pass').Count) {
        throw "Discovery controls failed: $($problems -join ', ')"
    }
    if ($LegacyRows) { Write-Output "Discovery verified: $($executed.Count) of $($selected.Count) controls." }
    else { $result }
} finally {
    foreach ($key in $originalEnvironment.Keys) {
        [Environment]::SetEnvironmentVariable($key, ($originalEnvironment[$key] ?? [NullString]::Value), 'Process')
    }
    if ($createdFixture) {
        Assert-ValidationDirectory $discoveryFixture
        $item = Get-Item -LiteralPath $discoveryFixture
        if ($item.Parent.FullName -ne [IO.Path]::GetFullPath($fixtureParent) -or
            $item.Name -cnotmatch '^n0reg-[0-9a-f]{32}$' -or
            ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to remove unverified fixture: $discoveryFixture"
        }
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
    }
}
