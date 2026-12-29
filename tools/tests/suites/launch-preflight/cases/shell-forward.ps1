Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'pwsh.exe' $outside "$foreignRoot/tools/xmake.ps1")) -ExpectedReason 'conflict'
