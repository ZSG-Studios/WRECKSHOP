# Case adapters bind the original Rust name to the included test file.
function Select-DotnetPackTest([string] $Name, [string] $Source) {
    if ($Name -cne $expected.Name -or $Source -cne $expected.Source) {
        throw "Expected $($expected.Name) in $($expected.Source), got $Name in $Source."
    }
    $folder = "$root/tools/addons/dotnet/pack/src"
    $owner = "$folder/$($expected.Module).rs"
    $include = 'include!("' + $Source + '");'
    $includes = @(Get-Content -LiteralPath $owner | Where-Object { $_.Trim() -ceq $include })
    $code = Get-Content -LiteralPath "$folder/$Source" -Raw
    if ($includes.Count -ne 1 -or [regex]::Matches($code, '(?m)^\s*#\[test\]').Count -ne 1 -or
        $code -cnotmatch ("(?m)^#\[test\]\r?\nfn " + $expected.Function + '\(\) \{\r?$')) {
        throw "Expected one included test $Name in $Source."
    }
    [pscustomobject]@{
        Id = $entry.Id; File = $entry.File; Name = $Name; Source = "tools/addons/dotnet/pack/src/$Source"
    }
}

function Get-DotnetPackSelection($Suite, $Plan, [hashtable] $Inventory) {
    $names = @($Inventory.UnitTests.wreckshop_dotnet_pack)
    if ($names.Count -ne 32 -or $Suite.Cases.Count -ne 32) { throw 'Expected exactly 32 native packer tests.' }
    $byId = @{}
    foreach ($name in $names) {
        if ($name -isnot [string] -or $name -cnotmatch '\A(?:(bundle|check|files|image|output)::)?tests::([a-z][a-z0-9_]*)\z') {
            throw "Unknown native packer test $name."
        }
        $module = $Matches[1] ?? 'main'
        $functionName = $Matches[2]
        $id = "$module-$($functionName.Replace('_','-'))"
        $byId.Add($id, @{
            Module = $module; Function = $functionName; Name = $name; Source = "tests/$module/$functionName.rs"
        })
    }
    $problems = @(Compare-Cases $byId.Keys $Suite.Cases.Id)
    if ($problems) { throw "Packer inventory differs. $($problems -join ', ')" }
    foreach ($entry in $Plan.Cases) {
        if ([IO.Path]::GetRelativePath($Plan.Root, $entry.File).Replace('\','/') -cne "cases/$($entry.Id).ps1") {
            throw "Unexpected source for $($entry.Id) [$($entry.File)]."
        }
        $expected = $byId[$entry.Id]
        $selected = @(& $entry.File)
        if ($selected.Count -ne 1 -or $selected[0].Id -cne $entry.Id -or $selected[0].File -cne $entry.File -or
            $selected[0].Name -cne $expected.Name -or $selected[0].Source -cne "tools/addons/dotnet/pack/src/$($expected.Source)") {
            throw "Incorrect packer selection for $($entry.Id) [$($entry.File)]."
        }
        $selected[0]
    }
}
