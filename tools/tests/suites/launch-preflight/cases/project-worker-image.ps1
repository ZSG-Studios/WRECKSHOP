Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'wreckshop-worker.exe' "$projectRoot\fake" $commandText)) -ExpectedReason 'conflict'
