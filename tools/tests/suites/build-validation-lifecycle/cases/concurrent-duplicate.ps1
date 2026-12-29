. "$PSScriptRoot/../fixture.ps1" -Capacity
# A second admission must be able to publish while the first scans.
# The injected peer uses only this case's synthetic ledger.
& {
    . "$f/tools/windows/validation-lifecycle.ps1"
    $scan = ${function:Get-EngineBuildInventory}
    function Get-EngineBuildInventory($OwnerRoot,$Ledger,$Tickets,$Observed,[switch]$Recheck) {
        $inventory = @(& $scan $OwnerRoot $Ledger $Tickets $Observed -Recheck:$Recheck)
        if ($Recheck) { return $inventory }
        $probe = Open-SlotLock (Join-Path $Ledger 'admission.lock')
        try {
            Write-SlotRecord "$Ledger/arrived.ticket.json" @{
                slot='arrived'; job='same-job'; peak=1024; floor=512; phase='empty'; scopeSha=$peer
            }
        } finally { $probe.Dispose() }
        $inventory
    }
    $peer = Scope 'arrived' 'same-job' 'empty'
    $mine = Scope 'scanning' 'same-job' 'empty'
    try {
        Register-SlotLifecycle $f 'scanning' 'same-job' 1024 512 'empty' $mine
        throw 'Concurrent duplicate job was admitted'
    } catch {
        if ($_.Exception.Message -notlike 'Resolve the previous slot*') { throw }
    }
    if (Test-Path -LiteralPath "$l/scanning.ticket.json") { throw 'Losing writer left a ticket' }
}
'PASS inventory does not lock admission and a concurrent duplicate remains excluded'
