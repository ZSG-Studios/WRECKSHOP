# Pure decision over a completed inventory. Only an explicit clear result
# can advance to the caller's unchanged capacity and ownership checks.
function Get-ProcessPreflightDecision {
    param(
        [object[]] $Rows,
        [bool] $InventoryComplete,
        [int] $CurrentProcessId,
        [string] $ProjectRoot
    )

    $result = [ordered]@{
        phase = 'process-preflight'
        status = 'blocked-before-tests'
        reason = 'inventory-error'
        testOutcome = 'not-run'
        selected = 0
        executed = 0
        passed = 0
    }
    if (!$InventoryComplete -or $null -eq $Rows -or !$ProjectRoot -or $CurrentProcessId -le 0) { return $result }

    $native = 'cargo.exe','rustc.exe','xmake.exe','wreckshop.exe','wreckshop-worker.exe'
    $shells = 'pwsh.exe','powershell.exe'
    $comparison = [StringComparison]::OrdinalIgnoreCase
    $conflict = $false
    try {
        foreach ($item in $Rows) {
            if ($null -eq $item -or !$item.Name) { return $result }
            if ($item.Name -notin $native -and $item.Name -notin $shells) { continue }
            if ($item.ProcessId -eq $CurrentProcessId) { continue }
            if (!$item.ExecutablePath -or !$item.CommandLine) {
                $result.reason = if (!$item.ExecutablePath -and !$item.CommandLine) { 'missing-both' }
                    elseif (!$item.ExecutablePath) { 'missing-ExecutablePath' }
                    else { 'missing-CommandLine' }
                return $result
            }
            if ($item.Name -in $native) {
                if ($item.ExecutablePath.StartsWith($ProjectRoot, $comparison) -or
                    $item.CommandLine.Contains($ProjectRoot, $comparison)) { $conflict = $true }
            } elseif ($item.CommandLine.Contains($ProjectRoot, $comparison) -and
                $item.CommandLine -match '(tools[\\/](cargo|wreckshop|xmake)\.ps1)') { $conflict = $true }
        }
    } catch {
        # Never return inventory exceptions or their attached process metadata.
        return $result
    }
    if ($conflict) {
        $result.reason = 'conflict'
    } else {
        $result.status = 'process-check-clear'
        $result.reason = 'none'
    }
    return $result
}
