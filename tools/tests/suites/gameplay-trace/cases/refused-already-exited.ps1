param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='refused-already-exited';reason='does not confirm the selected owned exchange';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows)
            ($rows | Where-Object kind -CEQ 'workerQualification').outcome='refused'
            ($rows | Where-Object kind -CEQ 'workerQualification').refusal='alreadyExited'
            ($rows | Where-Object kind -CEQ 'workerQualification').exitCode=9
            $rows
        }
    }}
'refused-already-exited'
