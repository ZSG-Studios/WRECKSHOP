# The process between has finished. It still counts, and no parent ID leads to the
# one that remains.
$script = (Get-HiddenStart (Get-HiddenStart 'Start-Sleep 60')) + '; $p.WaitForExit()'
$result = Invoke-Program $shell, '-NoProfile', '-NonInteractive', '-Command', $script
Assert-Caught (Test-Exit $result 0) '6 processes ran, expected the program and its console host',
    '2 processes remain: conhost, powershell', 'output held open after exit'
'leftover-grandchild'
