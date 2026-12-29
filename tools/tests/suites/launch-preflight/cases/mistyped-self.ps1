Confirm-SyntheticInventory -Rows @(@{Name='pwsh.exe';ProcessId=[string]$ownId}) -ExpectedReason 'inventory-error'
