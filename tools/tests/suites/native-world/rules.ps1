# One package execution for a full run. A focused run selects the exact
# native test and target, and must account for every other test filtered out.
function Read-WorldRuleResults([string] $Binary, [string] $Name) {
    $arguments = @('test', '-p', 'wreckshop-world')
    $exact = ''
    if ($focused) {
        $exact = $Name
        if ($Binary -ceq 'wreckshop_world') { $arguments += '--lib' }
        else { $arguments += '--test', 'world' }
    }
    $log = "$($Run.logs)/test.log"
    "cargo $($arguments -join ' ')$(if ($exact) { ' -- --exact ' + $exact })" | Set-Content -LiteralPath $log
    $errors = @()
    try { Invoke-WorldCargo $arguments $exact 2>&1 | Tee-Object -FilePath $log -Append | Out-Host }
    catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
    catch { $errors += $_.Exception.Message }

    $lines = @(Get-Content -LiteralPath $log)
    $read = Read-CargoTests $lines
    $observations = @{}
    for ($i = 0; $i -lt $read.Blocks.Count; $i++) {
        foreach ($item in $read.Blocks[$i].Tests) {
            $key = "$($read.Binaries[$i]): $($item.Name)"
            if ($observations.ContainsKey($key)) { $observations[$key] = 'ran twice' }
            else { $observations[$key] = $item.Status }
        }
    }
    if (!$focused) {
        $own = @{ IgnoredTests = $Inventory.IgnoredTests; UnitTests = @{} }
        foreach ($target in 'wreckshop_world', 'world') { $own.UnitTests[$target] = $Inventory.UnitTests[$target] }
        $tests = Compare-CargoTests $lines $own
        $Receipt.unitTests = $tests.Counts
        $Receipt.skipped = $tests.Skipped
        $errors += $tests.Problems
    } else {
        $filtered = $Inventory.UnitTests[$Binary].Count - 1
        $summary = @($lines -cmatch '^test result:')
        $last = $lines | Where-Object { $_ -match '\S' } | Select-Object -Last 1
        $blocks = $read.Blocks
        if (@($lines -cmatch '^(?:successes|failures):$').Count -or
            @($lines -cmatch '^test .* \.\.\. ').Count -ne 1 -or
            $read.Binaries.Count -ne 1 -or $read.Binaries[0] -cne $Binary -or $blocks.Count -ne 1 -or
            $blocks[0].Announced -ne 1 -or $blocks[0].Total -ne 1 -or $blocks[0].Tests.Count -ne 1 -or
            $blocks[0].Tests[0].Name -cne $Name -or $blocks[0].Tests[0].Status -cne 'ok' -or
            $blocks[0].Filtered -ne $filtered -or $summary.Count -ne 1 -or $last -cne $summary[0] -or
            $last -cnotmatch "^test result: ok\. 1 passed; 0 failed; 0 ignored; 0 measured; $filtered filtered out; finished in \d+(?:\.\d+)?s$") {
            $errors += "Expected only ${Binary}: $Name with $filtered filtered tests and one successful terminal summary."
        }
    }
    $artifacts = Get-TestArtifacts $lines
    if ($artifacts -is [string]) { $errors += "build.artifacts $artifacts" }
    else {
        foreach ($file in $artifacts.Keys) { $state.Artifacts[$file] = $artifacts[$file] }
    }
    if ($focused) {
        if ($artifacts -isnot [Collections.IDictionary] -or $artifacts.Count -ne 1 -or
            @($artifacts.Values -cnotmatch '\A[0-9A-F]{64}\z').Count) {
            $errors += 'A focused world rule requires exactly one hashed test binary.'
        }
        $observed = [int]$observations.ContainsKey("${Binary}: $Name")
        $passed = [int]($observed -and !$errors.Count)
        $Receipt.unitTests = @{
            expected = 1; executed = $observed; passed = $passed; failed = $observed - $passed
            ignored = 0; filtered = if ($blocks.Count -eq 1) { $blocks[0].Filtered } else { $null }
        }
    }
    @{ Observations = $observations; Errors = $errors }
}

function Invoke-WorldRule([string] $Code, [string] $Binary, [string] $Name) {
    if ($Name -cnotin $Inventory.UnitTests[$Binary] -or !($Name -cmatch '(?:^|::)w(\d\d)_') -or
        $Code -cne "0A-W$($Matches[1])") { throw "Unknown rule $Code ${Binary}: $Name" }
    $function = $Name.Split(':')[-1]
    if ($entry.Id -cne $function.Replace('_','-')) { throw "Wrong rule adapter for $Name." }
    $folder = if ($Binary -ceq 'world') { 'tests/cases/world' } else { "src/cases/$($Name.Split(':')[0])" }
    $native = "game/shared/world/$folder/$function.rs"
    if (!(Test-Path -LiteralPath (Join-Path $root $native) -PathType Leaf)) { throw "Missing $Name [$native]." }
    $entry | Add-Member -NotePropertyName NativeTest -NotePropertyValue $Name
    $entry | Add-Member -NotePropertyName NativeSource -NotePropertyValue $native
    if (!$state.Native) { $state.Native = Read-WorldRuleResults $Binary $Name }
    $status = $state.Native.Observations["${Binary}: $Name"]
    if (!$status) {
        return [pscustomobject]@{ Code = $Code; Observed = $false; Problem = "Missing ${Binary}: $Name [$native]" }
    }
    if ($focused -and $state.Native.Errors.Count) {
        return New-WorldOutcome $Code @("$Name [$native]"; $state.Native.Errors)
    }
    New-WorldOutcome $Code $(if ($status -cne 'ok') { "${Binary}: $Name [$native] $status" })
}
