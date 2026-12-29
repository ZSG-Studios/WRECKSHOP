param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='stale-movement-revision'; Error='a-entry changed position without revising the body'; Change={
        param($t)
        foreach ($row in ($t.authority + $t.recipients | Where-Object sample -CEQ 'a-entry')) {
            $row.revision = $t.authority[0].revision
        }
    } }
'stale-movement-revision'
