#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-CacheFixture $CaseRoot 'guest' {
    param($copy)
    $inventory = Get-Inventory
    $receipt = New-CacheGuestReceipt $copy $inventory
    $worker = $inventory.Suites | Where-Object Id -ceq 'worker-abi'
    # Reordering non-wire tests does not change the guest contract.
    foreach ($prefix in 'N', 'R') {
        $first = [array]::IndexOf($worker.Cases, "$($prefix)1")
        $second = [array]::IndexOf($worker.Cases, "$($prefix)2")
        if ($first -lt 0 -or $second -lt 0) { throw "Missing $prefix pair in the worker inventory." }
        $worker.Cases[$first], $worker.Cases[$second] = $worker.Cases[$second], $worker.Cases[$first]
        $expected = if ($prefix -ceq 'N') { 'current' } else { 'stale: tools/tests/expected.psd1 record' }
        if ((Get-ReceiptState $copy $inventory $receipt) -cne $expected) { throw "Wrong guest freshness after reordering $prefix cases." }
    }
}
