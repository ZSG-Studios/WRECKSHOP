Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'PWSH.EXE' $outside "$foreignRoot/TOOLS/WRECKSHOP.PS1")) -ExpectedReason 'conflict'
