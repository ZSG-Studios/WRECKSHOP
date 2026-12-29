Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'powershell.exe' $outside "$outside/tools/xmake.ps1")) -ExpectedReason 'none'
