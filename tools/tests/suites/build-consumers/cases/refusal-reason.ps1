param($copy, $list)
$shell = (Get-Process -Id $PID).Path
Assert-Findings (Test-Refusal 'x' 'bad tag' $shell @('-NoProfile', '-c', 'Write-Output "bad tag"; exit 1')) @()
Assert-Findings (Test-Refusal 'x' 'bad tag' $shell @('-NoProfile', '-c', 'Write-Output "crash"; exit 1')) `
    'consumers: x failed for another reason: crash'
Assert-Findings (Test-Refusal 'x' 'bad tag' $shell @('-NoProfile', '-c', 'exit 0')) 'consumers: x was accepted'
