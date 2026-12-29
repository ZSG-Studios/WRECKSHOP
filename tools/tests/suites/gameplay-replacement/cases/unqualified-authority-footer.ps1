param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='unqualified-authority-footer'; expected='Incomplete replacement authority producer'; change={
        param($f) $f.Host += '{"kind":"end","attempted":4,"written":3,"droppedRecords":1,"complete":false}'
    }}
'unqualified-authority-footer'
