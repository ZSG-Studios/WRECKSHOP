param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='qualification-unrelated-tick';reason='does not confirm the selected owned exchange';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows)
            ($rows | Where-Object kind -CEQ 'workerQualification').tick=2
            $rows
        }
    }}
'qualification-unrelated-tick'
