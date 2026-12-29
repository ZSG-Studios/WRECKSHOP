param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='unrelated-qualification-in-normal-run';reason='Unrelated worker qualification observation';change={
        param($f) Update-QualificationFixture $f { param($rows)
            $rows[0..($rows.Count-2)]
            @{kind='workerQualification';tick=3;requestId=18;requestedIncarnation=1;incarnation=1;workerPid=211;outcome='exited'}
            $rows[-1]
        }
    }}
'unrelated-qualification-in-normal-run'
