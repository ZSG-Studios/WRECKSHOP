param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$inputSet = New-TraceFixture
$result = ConvertFrom-LiveTrace @inputSet
if ($result.authority.Count -ne 4 -or $result.recipients.Count -ne 7 -or $result.worker.Count -ne 2 -or
    $result.worker[1].incarnation -ne 3 -or $result.worker[1].hostTick -ne 4 -or $result.worker[1].process -cne '113' -or
    $result.recipients[5].process -cne '104' -or $result.recipients[5].epoch -ne 2 -or
    $result.recipients[6].process -cne '105' -or $result.recipients[6].epoch -ne 3 -or
    $result.recipients[1].cueIds[0] -cne '201' -or $result.recipients[4].cueIds.Count -ne 0) {
    throw 'Fixture failed: disconnect-and-sparse-worker-restart'
}
'disconnect-and-sparse-worker-restart'
