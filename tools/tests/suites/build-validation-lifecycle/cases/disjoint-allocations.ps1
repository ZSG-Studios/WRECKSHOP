. "$PSScriptRoot/../fixture.ps1"
$a=Scope 'alpha' 'alpha-job' 'empty'
$b=Scope 'bravo' 'bravo-job' 'cache-only'
$launchers=@()
$errors=@()
try {
    $launchers+=Start-Launcher @('--init-slot=alpha','--phase=empty') '' 'alpha-job' $a
    $launchers+=Start-Launcher @('--init-slot=bravo','--phase=cache-only') '' 'bravo-job' $b
} finally {
    foreach ($launcher in $launchers) {
        try { End-Launcher $launcher pass }
        catch { $errors += $_.Exception.Message }
    }
}
if ($errors.Count) { throw ($errors -join [Environment]::NewLine) }
$tickets=@(Read-SlotTickets $l)
if ($tickets.Count -ne 2 -or
    @($tickets | Where-Object { $_.slot -ceq 'alpha' -and $_.job -ceq 'alpha-job' -and $_.scopeSha -ceq $a }).Count -ne 1 -or
    @($tickets | Where-Object { $_.slot -ceq 'bravo' -and $_.job -ceq 'bravo-job' -and $_.scopeSha -ceq $b }).Count -ne 1) {
    throw 'Concurrent allocation lost or exchanged a ticket'
}
'PASS concurrent disjoint allocations'
