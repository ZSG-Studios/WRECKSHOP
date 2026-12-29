Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'cargo.exe' ' ' $commandText)) -ExpectedReason 'missing-ExecutablePath'
