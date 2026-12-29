$result = Invoke-Program $shell, '-NoProfile', '-NonInteractive', '-Command', (Get-HiddenStart 'Start-Sleep 60')
Assert-Caught (Test-Exit $result 0) '4 processes ran, expected the program and its console host',
    '2 processes remain: conhost, powershell', 'output held open after exit'
'leftover-process'
