. "$PSScriptRoot/../fixture.ps1"
foreach ($reserved in 'admission','lifecycle') {
    End-Launcher (Start-Launcher @("--init-slot=$reserved",'--phase=empty') '' 'reserved-job' '') fail 'Reserved validation slot label'
    if (Test-Path -LiteralPath "$l/$reserved.ticket.json") { throw 'Reserved slot acquired a ticket' }
}
if ((Test-Path -LiteralPath "$l/admission.lock") -or (Test-Path -LiteralPath "$f/bootstrap-called.txt")) {
    throw 'Reserved label reached admission or bootstrap'
}
'PASS ledger names refused before admission'
