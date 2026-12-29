Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'pwsh.exe' $outside ' ')) -ExpectedReason 'missing-CommandLine'
