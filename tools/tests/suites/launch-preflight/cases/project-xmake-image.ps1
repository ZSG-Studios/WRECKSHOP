Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'xmake.exe' "$projectRoot\fake" $commandText)) -ExpectedReason 'conflict'
