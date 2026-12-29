param([hashtable] $Inputs)

$observed = Invoke-SimulatorCommand $Inputs.State 'unsupported'
if ($observed.Exit -ne 2 -or (Get-Item -LiteralPath $observed.Stdout).Length -ne 0) {
    throw 'Unsupported simulator command did not refuse with exit 2 and empty stdout.'
}
'unsupported-command-refusal'
