# All cases must map one-to-one to the existing 0A inventory. Keep cargo
# before the probes so the full run uses its freshly built example exactly once.
function Get-WorldPlan([string] $Directory, [string[]] $Expected, [string] $CaseId) {
    $suite = Read-RegisteredSuite $Directory
    if ($suite.Name -cne 'native-world' -or $Expected.Count -ne 35 -or $suite.Cases.Count -ne 35) {
        throw 'Expected the 35 native-world cases in suite.psd1 and expected.psd1.'
    }
    $entries = @(foreach ($entry in $suite.Cases) {
        if (!($entry.Id -cmatch '\A(w[0-9]{2}|[pgmn][1-5])-') -or
            [IO.Path]::GetRelativePath($Directory,$entry.File).Replace('\','/') -cne "cases/$($entry.Id).ps1") {
            throw "Invalid native-world/$($entry.Id) [$($entry.File)]"
        }
        [pscustomobject]@{ Id = $entry.Id; Code = "0A-$($Matches[1].ToUpperInvariant())"; File = $entry.File }
    })
    $order = @('0A-G1','0A-N3') + @(1..24 | ForEach-Object { '0A-W{0:D2}' -f $_ }) +
        @('0A-P1','0A-P2','0A-P3','0A-P4','0A-M1','0A-N1','0A-N2','0A-N4','0A-N5')
    $errors = @(Compare-Cases $Expected $entries.Code)
    if ($errors.Count -or ($order -join ',') -cne ($entries.Code -join ',')) {
        throw "World case order or inventory differs. $($errors -join '; ')"
    }
    if (!$CaseId) { return $entries }
    $selected = @($entries | Where-Object Id -ceq $CaseId)
    if ($selected.Count -ne 1) { throw "Unknown case native-world/$CaseId in $Directory/suite.psd1" }
    $selected
}

# A silent or misrouted script is not a passing assertion.
function New-WorldOutcome([string] $Code, [string[]] $Problems) {
    [pscustomobject]@{ Code = $Code; Observed = $true; Problem = @($Problems | Where-Object { $_ }) -join '; ' }
}

function Invoke-WorldCases([object[]] $Plan, [Collections.IDictionary] $Cases, [Collections.IDictionary] $Receipt,
    [hashtable] $Run, [hashtable] $Inventory, [string[]] $AllExpected) {
    . "$PSScriptRoot/helpers.ps1"
    . "$PSScriptRoot/rules.ps1"
    $focused = $Plan.Count -eq 1
    $state = @{ Native = $null; Probes = @{}; Artifacts = [ordered]@{} }
    $Receipt.build.artifacts = $state.Artifacts
    $probeFile = [IO.Path]::GetFullPath("$data/build/debug/examples/world-probe.exe")
    $expectedReport = @(Get-Content -LiteralPath "$root/$worldExpected")
    foreach ($entry in $Plan) {
        $where = "native-world/$($entry.Id) [$($entry.File)]"
        try {
            if ($entry.Code -cmatch '^0A-(P[1-4]|M1|N[124])$' -and !$state.Artifacts.Contains('world-probe.exe')) {
                if ($focused) { Invoke-WorldCargo @('build','-p','wreckshop-world','--example','world-probe') | Out-Host }
                $state.Artifacts['world-probe.exe'] = Get-ArtifactHash $probeFile
            }
            $answer = @(& $entry.File)
            if ($answer.Count -ne 1 -or $answer[0].Code -isnot [string] -or $answer[0].Code -cne $entry.Code -or
                $answer[0].Observed -isnot [bool] -or $answer[0].Problem -isnot [string]) {
                throw "Expected one result for $($entry.Code)."
            }
            $problem = $answer[0].Problem
            if ($answer[0].Observed) {
                $Cases[$entry.Code] = if ($problem) { "$where $problem" } else { '' }
            } else {
                # Keep an unobserved Cargo rule absent from the executed count.
                $state.Native.Errors += "$where $problem"
            }
            Write-Host $(if ($problem) { "FAIL $($entry.Code) $where $problem" } else { "PASS $($entry.Code)" })
            if ($entry.Code -clike '0A-W*' -and ($focused -or $entry.Code -ceq '0A-W24') -and $state.Native.Errors.Count) {
                throw ($state.Native.Errors -join [Environment]::NewLine)
            }
        } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
        catch { throw "$where $($_.Exception.Message)" }
    }
}

function Get-WorldProbe([string] $Code, [int] $Workers, [string] $Order) {
    if (!$state.Probes.ContainsKey($Code)) {
        $probe = Invoke-Probe $probeFile @("$Workers", $Order)
        $probe.Lines | Set-Content -LiteralPath "$($Run.logs)/$Code.log"
        $state.Probes[$Code] = $probe
    }
    $state.Probes[$Code]
}
