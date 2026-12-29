param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='missing-qualification-row';reason='Missing or unrelated worker qualification';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows) $rows | Where-Object kind -CNE 'workerQualification' }
    }}
'missing-qualification-row'
