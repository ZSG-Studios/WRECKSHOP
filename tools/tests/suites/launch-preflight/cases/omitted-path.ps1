Confirm-SyntheticInventory -Rows @([pscustomobject]@{ProcessId=$otherId;Name='cargo.exe';CommandLine=$foreignRoot}) -ExpectedReason 'missing-ExecutablePath'
