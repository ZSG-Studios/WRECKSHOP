param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='qualification-wrong-exit';reason='matching actual child exit';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows)
            ($rows | Where-Object kind -CEQ 'workerQualification').exitCode=11
            $rows
        }
    }}
'qualification-wrong-exit'
