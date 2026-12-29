#Requires -Version 7.2
# Copy nested data from PowerShell data files so a selected case cannot mutate sibling inputs.
function Copy-VerificationValue($Value) {
    if ($Value -is [hashtable]) {
        $copy = $Value.psbase.Clone()
        foreach ($key in $Value.psbase.Keys) { $copy[$key] = Copy-VerificationValue $Value[$key] }
        return $copy
    }
    if ($Value -is [array]) {
        $copy = $Value.Clone()
        for ($i = 0; $i -lt $Value.Length; $i++) { $copy[$i] = Copy-VerificationValue $Value[$i] }
        return ,$copy
    }
    return $Value
}

# Loading the inventory reads literal data and file metadata only.
function Resolve-SuiteSource([string] $Root, $Relative, [string] $Label) {
    if ($Relative -isnot [string] -or $Relative -cnotmatch '\A[a-zA-Z0-9_.-]+(?:/[a-zA-Z0-9_.-]+)*\.ps1\z') {
        throw "$Label requires a relative PowerShell source path."
    }
    $path = $Root
    $parts = $Relative.Split('/')
    for ($i = 0; $i -lt $parts.Length; $i++) {
        $part = $parts[$i]
        if ($part.StartsWith('.') -or $part.EndsWith('.')) { throw "$Label has an invalid source segment $part." }
        $path = Join-Path $path $part
        $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
        if ($item.Name -cne $part -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $item.PSIsContainer -ne ($i -lt $parts.Length - 1)) { throw "$Label source differs from $path." }
    }
    if (!$item.Length -or [IO.Path]::GetRelativePath($Root, $item.FullName).Replace('\','/') -cne $Relative) {
        throw "$Label source is empty or outside its suite."
    }
    $item.FullName
}

function Read-RegisteredSuite([string] $SuiteRoot) {
    $dir = Get-Item -LiteralPath $SuiteRoot -Force -ErrorAction Stop
    if (!$dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $dir.Name -cnotmatch '\A[a-z0-9]+(?:-[a-z0-9]+)*\z') { throw "Invalid suite folder $SuiteRoot." }
    $manifest = Get-Item -LiteralPath (Join-Path $dir.FullName 'suite.psd1') -Force -ErrorAction Stop
    if ($manifest.Name -cne 'suite.psd1' -or $manifest.PSIsContainer -or
        ($manifest.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Invalid manifest in $SuiteRoot." }
    $dataFile = Import-PowerShellDataFile -LiteralPath $manifest.FullName -ErrorAction Stop
    if ($dataFile -isnot [hashtable] -or $dataFile.Name -isnot [string] -or $dataFile.Name -cne $dir.Name -or
        $dataFile.Coordinator -isnot [string] -or $dataFile.Coordinator -cne 'run.ps1' -or
        $dataFile.Cases -isnot [array] -or !$dataFile.Cases.Count) { throw "Invalid suite declaration in $($manifest.FullName)." }
    $name = $dir.Name
    $runner = Resolve-SuiteSource $dir.FullName $dataFile.Coordinator $name
    $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $files = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    [void]$files.Add($runner)
    $cases = @(foreach ($entry in $dataFile.Cases) {
        if ($entry -isnot [hashtable] -or $entry.Id -isnot [string] -or
            $entry.Id -cnotmatch '\A[a-z0-9]+(?:-[a-z0-9]+)*\z' -or !$ids.Add($entry.Id)) {
            throw "Invalid or duplicate case '$($entry.Id)' in $name."
        }
        $file = Resolve-SuiteSource $dir.FullName $entry.File "$name/$($entry.Id)"
        if (!$files.Add($file)) { throw "Repeated source $file for $name/$($entry.Id)." }
        [pscustomobject]@{ Id = $entry.Id; File = $file }
    })
    [pscustomobject]@{ Name = $name; Root = $dir.FullName; Coordinator = $runner; Cases = $cases }
}

function Get-RegisteredSuites([string] $Root = "$PSScriptRoot/suites") {
    $directory = Get-Item -LiteralPath $Root -Force -ErrorAction Stop
    if (!$directory.PSIsContainer -or ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Invalid suite root $Root."
    }
    $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($dir in Get-ChildItem -LiteralPath $directory.FullName -Directory -Force -ErrorAction Stop | Sort-Object Name) {
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked suite folder $($dir.Name)." }
        if (!(Test-Path -LiteralPath (Join-Path $dir.FullName 'suite.psd1'))) { continue }
        $suite = Read-RegisteredSuite $dir.FullName
        if (!$names.Add($suite.Name)) { throw "Duplicate suite $($suite.Name)." }
        $suite
    }
}

function Resolve-SuiteSelection([object[]] $Suites, [object[]] $Selectors) {
    if (!$Selectors.Count) { throw 'Select at least one named suite or case.' }
    $selected = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $plans = @(foreach ($selector in $Selectors) {
        if ($selector -isnot [string] -or $selector -cnotmatch '\A[a-z0-9]+(?:-[a-z0-9]+)*(?:/[a-z0-9]+(?:-[a-z0-9]+)*)?\z') {
            throw "Invalid test selector '$selector'."
        }
        $name, $id = $selector.Split('/')
        $suite = @($Suites | Where-Object Name -ceq $name)
        if ($suite.Count -ne 1) { throw "Unknown or ambiguous test suite '$name'." }
        $cases = @($suite[0].Cases | Where-Object { !$id -or $_.Id -ceq $id })
        if (!$cases.Count -or ($id -and $cases.Count -ne 1)) { throw "Unknown or ambiguous test case '$selector'." }
        foreach ($case in $cases) {
            if (!$selected.Add("$name/$($case.Id)")) { throw "Overlapping selection at $name/$($case.Id)." }
        }
        [pscustomobject]@{
            Name = $name; CaseId = [string]$id; Root = $suite[0].Root; Coordinator = $suite[0].Coordinator
            Cases = $cases
        }
    })
    $plans
}

function Assert-SuiteResult($Plan, $Result) {
    $scope = if ($Plan.CaseId) { 'case' } else { 'suite' }
    if ($Result -is [array] -or ($Result -isnot [pscustomobject] -and $Result -isnot [Collections.IDictionary]) -or
        $Result.Suite -isnot [string] -or $Result.Suite -cne $Plan.Name -or
        $Result.Scope -isnot [string] -or $Result.Scope -cne $scope -or
        $Result.Result -isnot [string] -or $Result.Result -cne 'pass' -or
        $Result.Cases -isnot [array] -or $Result.Cases.Count -ne $Plan.Cases.Count) {
        throw "$($Plan.Name) requires one passing $scope result for $($Plan.Cases.Count) selected cases."
    }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($row in $Result.Cases) {
        $expected = @($Plan.Cases | Where-Object Id -ceq $row.Id)
        if ($row -is [array] -or ($row -isnot [pscustomobject] -and $row -isnot [Collections.IDictionary]) -or
            $row.Id -isnot [string] -or $expected.Count -ne 1 -or !$seen.Add($row.Id) -or
            $row.Result -isnot [string] -or $row.Result -cne 'pass' -or
            $row.File -isnot [string] -or $row.File -cne $expected[0].File) {
            throw "Unexpected, failed or repeated case $($Plan.Name)/$($row.Id) at '$($row.File)'."
        }
    }
}
