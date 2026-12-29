# Run each selected group in a fresh profile. The checkout and installed ZIP
# never share extension search paths, and the caller retains its environment.
function Invoke-FoundryProfile([string] $Directory, [scriptblock] $Body) {
    [void](New-Item -ItemType Directory -Path $Directory -ErrorAction Stop)
    Write-Host "Foundry output $Directory"
    $previous = @{}
    try {
        $profileRoot = Join-Path $Directory 'blender-user'
        foreach ($key in 'RESOURCES','CONFIG','EXTENSIONS','SCRIPTS','DATAFILES') {
            $name = "BLENDER_USER_$key"
            $previous[$name] = [Environment]::GetEnvironmentVariable($name)
            $path = if ($key -eq 'RESOURCES') { $profileRoot } else { Join-Path $profileRoot $key.ToLowerInvariant() }
            [Environment]::SetEnvironmentVariable($name, $path)
        }
        & $Body
    } finally {
        foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name]) }
    }
}

function Get-FoundrySelectors([object[]] $Cases) {
    foreach ($case in $Cases) { '--case'; $case.Id }
}

function Invoke-FoundryProcess(
    [string] $Stage, [string] $Executable, [string[]] $Arguments,
    [object[]] $Passing = @(), [string[]] $Fixtures = @()
) {
    $expected = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($case in $Passing) {
        if (!$expected.Add("FOUNDRY PASS $($case.Id) $($case.Source)")) { throw "Duplicate $($case.Id)" }
    }
    foreach ($fixture in $Fixtures) {
        $source = $fixture.Replace('-', '_')
        [void]$expected.Add("FOUNDRY GENERATED source-$fixture validation/source_cases/$source.py")
    }
    $lines = @(& $Executable @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
    foreach ($line in $lines) { Write-Host $line }
    if ($exitCode -ne 0) { throw "$Stage exited with code $exitCode." }
    foreach ($line in $lines) {
        if ([string]$line -cmatch '^FOUNDRY (PASS|GENERATED) ' -and !$expected.Remove([string]$line)) {
            throw "$Stage produced an unexpected or duplicate receipt '$line'."
        }
    }
    if ($expected.Count) { throw "$Stage omitted $($expected -join ', ')." }
}
