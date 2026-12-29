Confirm-SyntheticInventory -Rows @([pscustomobject]@{ProcessId=$otherId;Name='powershell.exe';ExecutablePath=$outside}) -ExpectedReason 'missing-CommandLine'
