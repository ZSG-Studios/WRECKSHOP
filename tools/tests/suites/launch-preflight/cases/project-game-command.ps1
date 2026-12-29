Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'wreckshop.exe' $outside "$commandText $projectRoot")) -ExpectedReason 'conflict'
