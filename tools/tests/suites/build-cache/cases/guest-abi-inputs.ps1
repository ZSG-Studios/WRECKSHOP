#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-CacheFixture $CaseRoot 'guest' {
    param($copy)
    $inventory = Get-Inventory
    $receipt = New-CacheGuestReceipt $copy $inventory
    foreach ($relative in 'checks.ps1', 'evidence.ps1', 'cases/guest-wire-order.ps1',
            'cases/guest-recovery-totals.ps1', 'cases/guest-terminal.ps1') {
        $path = "tools/tests/suites/native-abi/$relative"
        if ($receipt.inputPaths -cnotcontains $path) { throw "Missing guest input $path." }
        $file = "$copy/$path"
        $original = [IO.File]::ReadAllBytes($file)
        try {
            Add-Content -LiteralPath $file -Value '# changed'
            if ((Get-ReceiptState $copy $inventory $receipt) -cne "stale: $path") {
                throw "Changing $path did not invalidate the guest receipt."
            }
        } finally { [IO.File]::WriteAllBytes($file, $original) }
    }
    if ((Get-ReceiptState $copy $inventory $receipt) -cne 'current') { throw 'Restored guest inputs stayed stale.' }
}
