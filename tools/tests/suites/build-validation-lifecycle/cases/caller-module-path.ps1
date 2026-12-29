. "$PSScriptRoot/../fixture.ps1"
$a=Scope 'alpha' 'alpha-job' 'empty'
End-Launcher (Start-Launcher @('--init-slot=alpha','--phase=empty') '' 'alpha-job' $a) pass
End-Launcher (Start-Launcher @('--last-consumer','pass') 'alpha' 'alpha-job' $a) pass
# In-process calls expose environment changes that disappear when the launcher child exits.
$originalModules = [Environment]::GetEnvironmentVariable('PSModulePath','Process')
$callerModules = "$PSHOME/Modules" + [IO.Path]::PathSeparator + "$PSHOME/Modules"
Push-Location -LiteralPath $f
try {
    $env:PSModulePath = $callerModules
    try {
        & "$f/tools/xmake.ps1" '--recover-slot=alpha' "--scope-sha256=$a"
        throw 'Closed recovery accepted'
    } catch { if ($_.Exception.Message -cne 'Slot already finished') { throw } }
    if ($env:PSModulePath -cne $callerModules) { throw 'Recovery changed caller module path' }
    try {
        & "$f/tools/xmake.ps1" 'invalid'
        throw 'Unknown synthetic task accepted'
    } catch { if ($_.Exception.Message -cne 'Unexpected fake command') { throw } }
    if ($env:PSModulePath -cne $callerModules) { throw 'Task dispatch changed caller module path' }
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($originalModules ?? [NullString]::Value), 'Process')
    Pop-Location
}
'PASS caller module path restored after recovery and task refusals'
