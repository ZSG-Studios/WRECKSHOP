#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    $null = Invoke-Launcher $copy '' 'test'
    $runs = "$copy/.data/validation/workspace/test"
    # One cut off and one empty, sorted before and after the good run.
    foreach ($name in '2000-01-01_00-00-00', '2999-01-01_00-00-00') { [void][IO.Directory]::CreateDirectory("$runs/$name") }
    Set-Content -LiteralPath "$runs/2000-01-01_00-00-00/result.json" -Value '{ "subject": "work'
    Set-Content -LiteralPath "$runs/2999-01-01_00-00-00/result.json" -Value ''
    $run = Invoke-Launcher $copy '' 'stale'
    $lines = @($run.Output.Trim() -split '\r?\n' | Sort-Object)
    if ($run.Exit -or $lines.Count -ne 3 -or
        $lines[0] -cne 'workspace/test/2000-01-01_00-00-00 invalid: the receipt cannot be read' -or
        $lines[1] -cnotmatch '^workspace/test/\S+ current$' -or
        $lines[2] -cne 'workspace/test/2999-01-01_00-00-00 invalid: the receipt cannot be read') {
        throw "broken receipts: exit $($run.Exit), $($run.Output)"
    }
}
