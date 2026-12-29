param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeRefusal @{id='native-validator-unproven-result';reason='unconfirmed host validator fixture rejection';change={
        param($f) $f.Lines[2]=$f.Lines[2].Replace('unchanged=true','unchanged=false')
    }}
'native-validator-unproven-result'
