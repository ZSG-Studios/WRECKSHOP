param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='launcher-recovery-cites-unrelated-row';reason='fresh post-restart commit';interrupted=$true;change={
        param($f)
        $f.Launcher.workerInterruption.recoveredExchangeSequence = [long]$f.Launcher.workerInterruption.replacementSequence + 1
    }}
'launcher-recovery-cites-unrelated-row'
