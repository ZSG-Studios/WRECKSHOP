Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'wreckshop-client-incompatible.exe' $foreignRoot $commandText)) -ExpectedReason 'conflict'
