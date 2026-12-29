# Pure decision over a completed inventory. Only an explicit clear result
# can advance to the caller's unchanged capacity and ownership checks.
function Get-ProcessPreflightDecision {
    param(
        [object[]] $Rows,
        [object] $InventoryComplete,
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
    if ($InventoryComplete -isnot [bool] -or !$InventoryComplete -or $null -eq $Rows -or
        [string]::IsNullOrWhiteSpace($ProjectRoot) -or $CurrentProcessId -le 0) { return $result }

    $native = 'cargo.exe','rustc.exe','xmake.exe','wreckshop.exe','wreckshop-worker.exe','wreckshop-client-incompatible.exe'
    $shells = 'pwsh.exe','powershell.exe'
    $comparison = [StringComparison]::OrdinalIgnoreCase
    $conflict = $false
    try {
        foreach ($item in $Rows) {
            if ($null -eq $item -or $item.Name -isnot [string] -or [string]::IsNullOrWhiteSpace($item.Name)) { return $result }
            if ($item.Name -notin $native -and $item.Name -notin $shells) { continue }
            $id = $item.ProcessId
            if (($id -isnot [int] -and $id -isnot [uint32] -and $id -isnot [long]) -or $id -le 0) { return $result }
            if ($id -eq $CurrentProcessId) { continue }
            if ($item -is [Collections.IDictionary]) {
                $path = $item['ExecutablePath']
                $command = $item['CommandLine']
            } else {
                $path = ($item.PSObject.Properties['ExecutablePath'])?.Value
                $command = ($item.PSObject.Properties['CommandLine'])?.Value
            }
            if (($null -ne $path -and $path -isnot [string]) -or
                ($null -ne $command -and $command -isnot [string])) { return $result }
            $noPath = [string]::IsNullOrWhiteSpace($path)
            $noCommand = [string]::IsNullOrWhiteSpace($command)
            if ($noPath -or $noCommand) {
                $result.reason = if ($noPath -and $noCommand) { 'missing-both' }
                    elseif ($noPath) { 'missing-ExecutablePath' }
                    else { 'missing-CommandLine' }
                return $result
            }
            if ($item.Name -in $native) {
                if ($path.StartsWith($ProjectRoot, $comparison) -or
                    $command.Contains($ProjectRoot, $comparison)) { $conflict = $true }
            } elseif ($command.Contains($ProjectRoot, $comparison) -and
                $command -match '(tools[\\/](cargo|wreckshop|xmake)\.ps1)') { $conflict = $true }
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
