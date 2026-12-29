#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    New-AbiLauncher $copy
    $receipt = Assert-AbiRun $copy @()
    # 51 cases in each guest, then the 35 worker cases: N1-8, A1-3, B1-6, C1-6, D1-7, E1-4 and K1.
    $guests = @($inventory.Packages | Where-Object State -eq 'current').Count
    $counts = $receipt.counts
    if ($counts.expectedGuests -ne $guests -or $counts.passedGuests -ne $guests -or
        $counts.executed -ne $counts.expected -or $counts.guests -ne $guests -or
        $counts.expected -ne 51 * $guests + 35 -or $counts.passed -ne $counts.expected -or
        @($receipt.guests).Count -ne $guests -or @($receipt.guests.log).Where({ $_ })) { throw ($receipt | ConvertTo-Json -Depth 6) }
    $controls = [ordered]@{
        swap = @('results: movement-c child identity differs')
        stale = @('results: movement-c child identity differs')
        time = @('results: movement-c child time differs')
        start = @('results: movement-c child did not pass exactly one fixture')
        bytes = @('results: movement-c child artifact differs')
        log = @('results: movement-c child log differs')
        repeat = @('results: duplicate case movement-c', 'results: missing case movement-c')
    }
    foreach ($key in $controls.Keys) {
        $flag = "$copy/tools/stub-$key"
        Set-Content -LiteralPath $flag -Value 'control'
        try { [void](Assert-AbiRun $copy $controls[$key]) }
        finally { Remove-Item -LiteralPath $flag }
    }
}
