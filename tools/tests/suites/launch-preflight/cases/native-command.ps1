Confirm-SyntheticInventory -Rows @((New-SyntheticRow 'CARGO.EXE' $outside "$commandText $foreignRoot")) -ExpectedReason 'conflict'
