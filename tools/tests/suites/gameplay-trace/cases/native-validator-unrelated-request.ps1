param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeRefusal @{id='native-validator-unrelated-request';reason='lacks its ordinary worker exchange counterpart';change={
        param($f) $f.Lines[2]=$f.Lines[2].Replace('request=19','request=99')
    }}
'native-validator-unrelated-request'
