param($copy, $list)
$paths = @(Get-CheckoutInputs $copy @('tools'))
$receipt = @{ subject = 'workspace/consumers'; inputPaths = $paths; inputs = Get-InputHashes $copy $paths } |
    ConvertTo-Json -Depth 4 | ConvertFrom-Json
if ((Get-ReceiptState $copy (Get-Inventory) $receipt) -cne 'current') { throw 'Expected an unchanged checkout.' }
Set-Content -LiteralPath "$copy/new-source.txt" -Value 'new source'
foreach ($subject in 'workspace/consumers','workspace/target') {
    $receipt.subject = $subject
    if ((Get-ReceiptState $copy (Get-Inventory) $receipt) -cne 'stale: new-source.txt') {
        throw "$subject omitted a new checkout input."
    }
}
Set-Content -LiteralPath "$copy/tools/new-reader.ps1" -Value "# reads movement-rust"
Set-Content -LiteralPath "$copy/tools/tests/suites/build-consumers/cases/unregistered.ps1" -Value "# reads movement-rust"
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: unlisted consumer tools/new-reader.ps1'
    'consumers: unlisted consumer tools/tests/suites/build-consumers/cases/unregistered.ps1'
)
