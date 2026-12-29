Confirm-SyntheticInventory -Rows @(@{Name='pwsh.exe';ProcessId=[uint32]$otherId}) -ExpectedReason 'missing-both'
