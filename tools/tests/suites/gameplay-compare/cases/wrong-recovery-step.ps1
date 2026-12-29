param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='wrong-recovery-step'; Error='fresh-worker-control authority position differs from the authored lane'; Change={
        param($t)
        foreach ($row in ($t.authority + $t.recipients | Where-Object sample -CEQ 'fresh-worker-control')) {
            $row.positionMm = @(90,0,0)
        }
    } }
'wrong-recovery-step'
