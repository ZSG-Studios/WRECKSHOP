param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$f=New-CueSample
$r=Read-ContactCueProjection @f
if (($r.Cues.Role -join ',') -cne 'Host,A:1,B:1' -or ($r.Cues.SourceRef -join ',') -cne 'authority:4,A:1:11:9,B:1:12:9' -or
    $r.GuestVerdict -cne 'Missing-Daybreak' -or $r.Contains('Evidence')) { throw 'Wrong result scope' }
foreach ($c in $r.Cues) {
    if ($c.Count -ne 6 -or $c.Id -cne '51' -or $c.CommittedTick -isnot [long] -or $c.CommittedTick -ne 1103 -or
        $c.BeginRef -cne 'authority:2' -or $c.BodyId -cne '17') { throw 'Wrong cue fields' }
}
'PASS restored three-row projection'
