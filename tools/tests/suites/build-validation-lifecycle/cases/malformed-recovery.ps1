. "$PSScriptRoot/../fixture.ps1"
End-Launcher (Start-Launcher @('--recover-slot=incomplete') '' '' '') fail 'Use --recover-slot='
if (Test-Path -LiteralPath "$f/bootstrap-called.txt") { throw 'Malformed recovery reached bootstrap' }
'PASS malformed recovery refused before bootstrap'
