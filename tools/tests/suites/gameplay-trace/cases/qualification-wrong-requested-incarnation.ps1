param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='qualification-wrong-requested-incarnation';reason='does not confirm the selected owned exchange';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows)
            ($rows | Where-Object kind -CEQ 'workerQualification').requestedIncarnation=3
            $rows
        }
    }}
'qualification-wrong-requested-incarnation'
