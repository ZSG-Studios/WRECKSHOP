Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'pwsh.exe' "$projectRoot\tool" "$commandText $projectRoot")) -ExpectedReason 'none'
