Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'pwsh.exe' $outside 7)) -ExpectedReason 'inventory-error'
