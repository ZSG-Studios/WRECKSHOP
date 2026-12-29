Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'unrelated.exe' $null $null)) -ExpectedReason 'none'
