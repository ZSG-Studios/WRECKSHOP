Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'powershell.exe' $outside "$foreignRoot\tools\cargo.ps1")) -ExpectedReason 'conflict'
